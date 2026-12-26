package com.abbasbuddy.app
import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import com.yausername.youtubedl_android.YoutubeDLRequest
import java.io.File
import java.util.UUID

enum class Mode(val label: String) { TV("TV-compatible MP4"), MAX("Maximum quality"), AUDIO("Audio only") }
data class Job(
    val id: String = UUID.randomUUID().toString(),
    val url: String, val height: Int, val mode: Mode,
    var title: String = "Preparing…", var state: String = "Waiting",
    var progress: Float = 0f, var detail: String = "", var fileName: String = ""
)

object Engine {
    @Volatile var ready = false; private set
    @Volatile var error: String = ""; private set
    private val mutex = Mutex()
    suspend fun ensure(context: Context): Result<Unit> {
        if (ready) return Result.success(Unit)
        return mutex.withLock {
            if (ready) return@withLock Result.success(Unit)
            withContext(Dispatchers.IO) {
                runCatching {
                    YoutubeDL.getInstance().init(context.applicationContext)
                    runCatching { FFmpeg.getInstance().init(context.applicationContext) }
                    ready = true; error = ""
                }.onFailure { error = it.message ?: it.javaClass.simpleName }
            }
        }
    }
}

object Downloader {
    fun formatFor(height: Int, mode: Mode): String = when (mode) {
        Mode.TV -> "bestvideo[height<=$height][vcodec^=avc1]+bestaudio[acodec^=mp4a]/bestvideo[height<=$height][ext=mp4]+bestaudio[ext=m4a]/best[height<=$height][vcodec^=avc1][acodec^=mp4a]/best[height<=$height][ext=mp4]"
        Mode.MAX -> "bestvideo[height<=$height]+bestaudio/best[height<=$height]/best"
        Mode.AUDIO -> "bestaudio[ext=m4a]/bestaudio/best"
    }

    suspend fun download(context: Context, job: Job, subtitles: Boolean, onUpdate: () -> Unit): Result<String> {
        Engine.ensure(context).onFailure {
            job.state = "Failed"
            job.detail = "Download engine could not start on this phone. Restart the app and try again."
            onUpdate(); return Result.failure(it)
        }
        return runCatching {
            val workDir = File(context.getExternalFilesDir(Environment.DIRECTORY_MOVIES), "AbbasBuddy").apply { mkdirs() }
            val strategies = listOf<String?>(null, "tv,android_vr", "mweb,web_safari", "web_embedded,android,ios")
            var lastError: Throwable? = null
            for ((index, clients) in strategies.withIndex()) {
                try {
                    job.state = if (index == 0) "Downloading" else "Trying another way…"; onUpdate()
                    val request = YoutubeDLRequest(job.url)
                    request.addOption("-f", formatFor(job.height, job.mode))
                    request.addOption("-o", File(workDir, "%(title).80s [%(id)s].%(ext)s").absolutePath)
                    request.addOption("--no-playlist")
                    request.addOption("--no-mtime")
                    if (job.mode == Mode.TV) request.addOption("--merge-output-format", "mp4")
                    if (job.mode == Mode.AUDIO) { request.addOption("-x"); request.addOption("--audio-format", "m4a") }
                    if (subtitles && job.mode != Mode.AUDIO) {
                        request.addOption("--write-subs"); request.addOption("--write-auto-subs")
                        request.addOption("--sub-langs", "en.*"); request.addOption("--embed-subs")
                    }
                    if (clients != null) request.addOption("--extractor-args", "youtube:player_client=$clients")
                    val before = workDir.listFiles()?.map { it.name }?.toSet() ?: emptySet()
                    YoutubeDL.getInstance().execute(request, job.id) { progress, eta, line ->
                        job.progress = (progress / 100f).coerceIn(0f, 1f)
                        job.detail = if (eta > 0) "${progress.toInt()}% · about ${eta}s left" else "${progress.toInt()}%"
                        if (line.contains("[download] Destination:")) {
                            job.title = line.substringAfterLast("/").substringBefore(" [")
                        }
                        onUpdate()
                    }
                    val produced = workDir.listFiles()
                        ?.filter { it.name !in before && !it.name.endsWith(".part") }
                        ?.maxByOrNull { it.lastModified() }
                        ?: throw IllegalStateException("Download finished but no file was produced")
                    job.title = produced.nameWithoutExtension.substringBeforeLast(" [")
                    val savedName = saveToDownloads(context, produced)
                    produced.delete()
                    job.fileName = savedName; job.progress = 1f; job.state = "Completed"; job.detail = "Saved to Downloads/Abbas Buddy"
                    onUpdate()
                    return@runCatching savedName
                } catch (t: Throwable) {
                    lastError = t
                    val msg = (t.message ?: "").lowercase()
                    if (listOf("private video", "video unavailable", "has been removed", "not available in your country")
                            .any { msg.contains(it) }) break
                }
            }
            throw lastError ?: IllegalStateException("Download failed")
        }
    }

    private fun saveToDownloads(context: Context, file: File): String {
        val mime = when (file.extension.lowercase()) {
            "mp4" -> "video/mp4"; "mkv" -> "video/x-matroska"; "webm" -> "video/webm"
            "m4a" -> "audio/mp4"; "mp3" -> "audio/mpeg"; else -> "application/octet-stream"
        }
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, file.name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Abbas Buddy")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not save to Downloads")
            context.contentResolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } }
            values.clear(); values.put(MediaStore.Downloads.IS_PENDING, 0)
            context.contentResolver.update(uri, values, null, null)
            return file.name
        }
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "Abbas Buddy").apply { mkdirs() }
        val dest = File(dir, file.name); file.copyTo(dest, overwrite = true); return dest.name
    }

    fun friendlyError(t: Throwable): String {
        val m = (t.message ?: "").lowercase()
        return when {
            "private" in m -> "This video is private, so it cannot be downloaded."
            "unavailable" in m || "removed" in m -> "This video is deleted or unavailable."
            "country" in m || "region" in m -> "This video is blocked in your country."
            "sign in" in m || "age" in m -> "YouTube asked for sign-in for this video. Try again in a few minutes."
            else -> "Download could not finish. Check your internet and press Try again."
        }
    }
}
