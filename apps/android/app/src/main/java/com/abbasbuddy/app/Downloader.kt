package com.abbasbuddy.app
import android.content.ContentValues
import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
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
import java.util.concurrent.TimeUnit

enum class Mode(val label: String) {
    TV("TV-compatible MP4"),
    MAX("Maximum quality (TV-safe MP4)"),
    AUDIO("Audio only")
}
data class Job(
    val id: String = UUID.randomUUID().toString(),
    val url: String, var height: Int, val mode: Mode,
    var title: String = "Preparing…", var state: String = "Waiting",
    var progress: Float = 0f, var detail: String = "", var fileName: String = ""
)

/** The download could not be proven TV-safe, so it must never be saved. */
private class TvSafeException(message: String, cause: Throwable? = null) :
    Exception(message, cause)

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
                    // Not optional any more: every finished download is
                    // normalised + verified with the bundled FFmpeg before
                    // it may complete, so a broken FFmpeg init must fail
                    // loudly here instead of silently saving unverified
                    // (possibly silent-on-TV) files later.
                    FFmpeg.getInstance().init(context.applicationContext)
                    ready = true; error = ""
                }.onFailure { error = it.message ?: it.javaClass.simpleName }
            }
        }
    }
}

object Downloader {
    // v1.7.0: EVERY video mode is TV-safe. "Maximum" used to select
    // bestvideo+bestaudio with no codec limits, producing MKV/Opus/
    // AV1/VP9 files that play on a phone but are silent (or refused)
    // on a TV/LCD - exactly how the audio bug kept coming back.
    // Maximum now means the highest TV-safe MP4 at or below the chosen
    // height: H.264 (avc1) video + AAC-LC (mp4a.40.2) audio, <=1080p,
    // <=30fps preferred. Selection is only the first line of defence;
    // normalizeAndVerify() below is the proof.
    private fun tvSafeSelector(height: Int): String {
        val h = minOf(height, 1080)
        return "bestvideo[height<=$h][fps<=30][vcodec^=avc1]+bestaudio[acodec=mp4a.40.2]" +
            "/bestvideo[height<=$h][vcodec^=avc1]+bestaudio[acodec=mp4a.40.2]" +
            "/bestvideo[height<=$h][vcodec^=avc1]+bestaudio[acodec^=mp4a]" +
            "/best[height<=$h][vcodec^=avc1][acodec^=mp4a]"
    }

    fun formatFor(height: Int, mode: Mode): String = when (mode) {
        Mode.TV, Mode.MAX -> tvSafeSelector(height)
        Mode.AUDIO -> "bestaudio[acodec^=mp4a]/bestaudio/best"
    }

    private val mediaExtensions = setOf(
        "mp4", "m4v", "mkv", "webm", "mov", "ts", "3gp",
        "m4a", "mp3", "opus", "ogg", "wav", "flac", "aac"
    )
    private val subtitleExtensions = setOf("srt", "vtt", "ass")

    suspend fun download(context: Context, job: Job, subtitles: Boolean, onUpdate: () -> Unit): Result<String> {
        Engine.ensure(context).onFailure {
            job.state = "Failed"
            job.detail = "Download engine could not start on this phone. Restart the app and try again."
            onUpdate(); return Result.failure(it)
        }
        // TV-safe ceiling: nothing above 1080p is ever produced, whatever
        // quality chip was picked, and the queue/history must say so.
        if (job.mode != Mode.AUDIO) job.height = minOf(job.height, 1080)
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
                    // NEVER embed subtitles/thumbnail/metadata into the
                    // video file: embedded mov_text + attached-picture
                    // streams make some TVs/LCDs refuse the audio (or
                    // the whole file). Subtitles stay a sidecar file.
                    request.addOption("--no-embed-subs")
                    request.addOption("--no-embed-thumbnail")
                    request.addOption("--no-embed-metadata")
                    if (job.mode != Mode.AUDIO) {
                        // Both TV and Maximum merge to MP4. No merger
                        // postprocessor-args: those only run when yt-dlp
                        // merges, so a single combined format bypassed
                        // them completely. Normalisation below always
                        // runs, merged or not.
                        request.addOption("--merge-output-format", "mp4")
                    } else {
                        request.addOption("-x"); request.addOption("--audio-format", "m4a")
                    }
                    if (subtitles && job.mode != Mode.AUDIO) {
                        request.addOption("--write-subs"); request.addOption("--write-auto-subs")
                        request.addOption("--sub-langs", "en.*")
                        request.addOption("--sub-format", "srt/best")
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
                        ?.filter {
                            it.name !in before && !it.name.endsWith(".part") &&
                                !it.name.contains(".tvfix.") &&
                                it.extension.lowercase() in mediaExtensions
                        }
                        ?.maxByOrNull { it.lastModified() }
                        ?: throw IllegalStateException("Download finished but no file was produced")
                    job.title = produced.nameWithoutExtension.substringBeforeLast(" [")
                    val baseName = produced.nameWithoutExtension
                    val sidecars = workDir.listFiles()?.filter {
                        it.name.startsWith("$baseName.") &&
                            it.extension.lowercase() in subtitleExtensions
                    } ?: emptyList()
                    // Always normalise + verify before anything is saved
                    // to Downloads. If this throws, the strategy loop
                    // retries another way; if every way fails the job is
                    // Failed and nothing unverified is ever saved.
                    job.state = "Making TV-safe…"
                    job.detail = "Checking picture and sound for your TV…"
                    onUpdate()
                    val finalFile = normalizeAndVerify(context, produced, job.mode)
                    val savedName = saveToDownloads(context, finalFile)
                    finalFile.delete()
                    sidecars.forEach { sidecar ->
                        runCatching { saveToDownloads(context, sidecar) }
                        sidecar.delete()
                    }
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

    // -- TV-safe normalisation & verification ---------------------------
    // Selection alone is a promise; this is the proof. Every finished
    // download is rewritten with the bundled FFmpeg to exactly one
    // H.264 video stream (copied only when already strict-safe,
    // otherwise re-encoded High@L4.1 yuv420p <=30fps <=1080p) + one
    // AAC-LC 48kHz stereo audio stream, extra streams stripped, moov
    // atom first. The result is probed with MediaExtractor and only a
    // file that passes every check may be saved to Downloads.

    private data class TrackInfo(
        val index: Int, val mime: String,
        val width: Int, val height: Int, val frameRate: Int?,
        val sampleRate: Int, val channels: Int,
        val profile: Int?, val level: Int?, val aacProfile: Int?,
        val rotation: Int
    )

    private fun MediaFormat.intOrNull(key: String): Int? =
        runCatching { getInteger(key) }.getOrNull()

    private fun probe(file: File): List<TrackInfo> {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.absolutePath)
            return (0 until extractor.trackCount).map { i ->
                val format = extractor.getTrackFormat(i)
                TrackInfo(
                    index = i,
                    mime = format.getString(MediaFormat.KEY_MIME) ?: "",
                    width = format.intOrNull(MediaFormat.KEY_WIDTH) ?: 0,
                    height = format.intOrNull(MediaFormat.KEY_HEIGHT) ?: 0,
                    frameRate = format.intOrNull(MediaFormat.KEY_FRAME_RATE),
                    sampleRate = format.intOrNull(MediaFormat.KEY_SAMPLE_RATE) ?: 0,
                    channels = format.intOrNull(MediaFormat.KEY_CHANNEL_COUNT) ?: 0,
                    profile = format.intOrNull(MediaFormat.KEY_PROFILE),
                    level = format.intOrNull(MediaFormat.KEY_LEVEL),
                    aacProfile = format.intOrNull(MediaFormat.KEY_AAC_PROFILE),
                    rotation = format.intOrNull(MediaFormat.KEY_ROTATION) ?: 0
                )
            }
        } finally {
            extractor.release()
        }
    }

    /**
     * Frame rate from the first samples' presentation times, because
     * KEY_FRAME_RATE is often absent from MP4 track formats. Returns
     * null when there are too few samples to judge (very short clip).
     */
    private fun estimateFps(file: File, trackIndex: Int): Double? {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.absolutePath)
            extractor.selectTrack(trackIndex)
            val times = ArrayList<Long>()
            while (times.size < 240) {
                val time = extractor.sampleTime
                if (time < 0) break
                times.add(time)
                if (!extractor.advance()) break
            }
            if (times.size < 10) return null
            times.sort()
            val deltas = times.zipWithNext { a, b -> b - a }.filter { it > 0 }.sorted()
            if (deltas.isEmpty()) return null
            val median = deltas[deltas.size / 2]
            return if (median > 0) 1_000_000.0 / median else null
        } catch (t: Throwable) {
            return null
        } finally {
            extractor.release()
        }
    }

    private fun fpsTooHigh(file: File, video: TrackInfo): Boolean {
        if ((video.frameRate ?: 0) > 30) return true
        val estimated = estimateFps(file, video.index)
        return estimated != null && estimated > 30.5
    }

    // AVC profile values (MediaCodecInfo.CodecProfileLevel):
    // Baseline/ConstrainedBaseline = 1, Main = 2, High = 8.
    // AVC level values: 4.1 = 4096; anything above is not TV-safe here.
    private fun profileLevelSafe(video: TrackInfo): Boolean {
        val profile = video.profile
        if (profile != null && profile > 0 && profile !in setOf(1, 2, 8)) return false
        val level = video.level
        if (level != null && level > 4096) return false
        return true
    }

    private fun videoCopySafe(file: File, video: TrackInfo): Boolean =
        video.mime == "video/avc" &&
            video.rotation == 0 &&
            video.width in 1..1920 && video.height in 1..1080 &&
            profileLevelSafe(video) &&
            !fpsTooHigh(file, video)

    private fun normalizeAndVerify(context: Context, produced: File, mode: Mode): File {
        val audioOnly = mode == Mode.AUDIO
        val tracks = runCatching { probe(produced) }.getOrElse {
            produced.delete()
            throw TvSafeException("tv-safe check could not read the downloaded file", it)
        }
        if (tracks.none { it.mime.startsWith("audio/") }) {
            produced.delete()
            throw TvSafeException("tv-safe: downloaded file has no sound track")
        }
        val video = if (audioOnly) null
            else tracks.firstOrNull { it.mime.startsWith("video/") }
        if (!audioOnly && video == null) {
            produced.delete()
            throw TvSafeException("tv-safe: downloaded file has no video track")
        }
        val outExt = if (audioOnly) "m4a" else "mp4"
        val baseName = produced.nameWithoutExtension
        val tmp = File(produced.parentFile, "$baseName.tvfix.$outExt")
        tmp.delete()
        val args = mutableListOf("-y", "-v", "error", "-i", produced.absolutePath)
        if (audioOnly) {
            args += listOf("-map", "0:a:0", "-vn")
        } else {
            // Exactly one video + one audio stream out; subtitle,
            // thumbnail and any other extra streams are stripped.
            args += listOf("-map", "0:v:0", "-map", "0:a:0")
            if (videoCopySafe(produced, video!!)) {
                args += listOf("-c:v", "copy")
            } else {
                // The bundled FFmpeg (youtubedl-android 0.18.1) is a
                // full GPL build with libx264 (--enable-libx264,
                // libx264.so.164 in the AAR), so re-encode properly.
                // If it ever fails, the job fails - never a fallback
                // to an unverified or non-H.264 file.
                args += listOf(
                    "-vf",
                    "scale='min(1920,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,fps=30",
                    "-c:v", "libx264", "-preset", "veryfast", "-crf", "18",
                    "-maxrate", "12M", "-bufsize", "24M",
                    "-pix_fmt", "yuv420p", "-profile:v", "high", "-level:v", "4.1"
                )
            }
        }
        // Audio is ALWAYS re-encoded, whatever was downloaded: AAC-LC
        // 48kHz stereo is the one format every TV/LCD plays.
        args += listOf(
            "-c:a", "aac", "-profile:a", "aac_low", "-b:a", "192k",
            "-ar", "48000", "-ac", "2", "-movflags", "+faststart"
        )
        if (!audioOnly) args += listOf("-brand", "isom")
        args += tmp.absolutePath
        try {
            runFfmpeg(context, args)
            if (!tmp.isFile || tmp.length() == 0L) {
                throw TvSafeException("tv-safe conversion produced no file")
            }
            verifyTvSafe(tmp, audioOnly)
        } catch (t: Throwable) {
            tmp.delete()
            produced.delete()
            throw if (t is TvSafeException) t
                else TvSafeException("tv-safe conversion failed: ${t.message}", t)
        }
        produced.delete()
        val finalFile = File(produced.parentFile, "$baseName.$outExt")
        if (tmp.absolutePath != finalFile.absolutePath && !tmp.renameTo(finalFile)) {
            tmp.copyTo(finalFile, overwrite = true)
            tmp.delete()
        }
        return finalFile
    }

    private fun verifyTvSafe(file: File, audioOnly: Boolean) {
        fun fail(reason: String): Nothing =
            throw TvSafeException("tv-safe verification failed: $reason")
        val tracks = runCatching { probe(file) }
            .getOrElse { fail("could not probe finished file") }
        val audios = tracks.filter { it.mime.startsWith("audio/") }
        val videos = tracks.filter { it.mime.startsWith("video/") }
        if (audioOnly) {
            if (tracks.size != 1 || audios.size != 1) {
                fail("audio file must contain exactly one audio stream, found ${tracks.size} streams")
            }
        } else {
            if (tracks.size != 2 || videos.size != 1 || audios.size != 1) {
                fail("file must contain exactly one video + one audio stream, found ${tracks.size} streams")
            }
            val video = videos[0]
            if (video.mime != "video/avc") fail("video is ${video.mime}, not H.264")
            if (video.width !in 1..1920 || video.height !in 1..1080) {
                fail("video is ${video.width}x${video.height}, above 1920x1080")
            }
            if (!profileLevelSafe(video)) {
                fail("H.264 profile/level ${video.profile}/${video.level} is not Baseline/Main/High <=4.1")
            }
            if (fpsTooHigh(file, video)) fail("video frame rate is above 30fps")
        }
        val audio = audios[0]
        if (audio.mime != "audio/mp4a-latm") fail("audio is ${audio.mime}, not AAC")
        // AACObjectLC = 2 when the extractor reports a profile at all.
        if (audio.aacProfile != null && audio.aacProfile != 2) {
            fail("audio is not AAC-LC (profile ${audio.aacProfile})")
        }
        if (audio.sampleRate != 48000) fail("audio sample rate is ${audio.sampleRate}, not 48000")
        if (audio.channels != 2) fail("audio has ${audio.channels} channels, not stereo")
        if (!moovFirst(file)) fail("moov atom is not first (no faststart)")
    }

    /** True when the moov atom sits before mdat (faststart). */
    private fun moovFirst(file: File): Boolean {
        return try {
            val head = ByteArray(8 * 1024 * 1024)
            val read = file.inputStream().use { input ->
                var total = 0
                while (total < head.size) {
                    val n = input.read(head, total, head.size - total)
                    if (n < 0) break
                    total += n
                }
                total
            }
            val moov = indexOfBytes(head, read, "moov")
            val mdat = indexOfBytes(head, read, "mdat")
            moov != -1 && (mdat == -1 || moov < mdat)
        } catch (t: Throwable) {
            false
        }
    }

    private fun indexOfBytes(data: ByteArray, length: Int, needle: String): Int {
        val pattern = needle.toByteArray(Charsets.US_ASCII)
        if (length < pattern.size) return -1
        outer@ for (i in 0..length - pattern.size) {
            for (j in pattern.indices) {
                if (data[i + j] != pattern[j]) continue@outer
            }
            return i
        }
        return -1
    }

    /**
     * Runs the FFmpeg binary bundled by youtubedl-android. That library
     * exposes no execute() API (its FFmpeg class only has init()), so
     * the binary is invoked the same way the library itself wires it
     * for yt-dlp: libffmpeg.so in the native library dir, with
     * LD_LIBRARY_PATH pointing at the extracted packages' usr/lib.
     */
    private fun runFfmpeg(context: Context, args: List<String>) {
        val nativeDir = context.applicationInfo.nativeLibraryDir
        val binary = File(nativeDir, "libffmpeg.so")
        if (!binary.isFile) {
            throw TvSafeException("tv-safe converter is missing on this phone")
        }
        val packages = File(File(context.noBackupFilesDir, "youtubedl-android"), "packages")
        val libraryPath = listOf(
            File(packages, "python/usr/lib").absolutePath,
            File(packages, "ffmpeg/usr/lib").absolutePath,
            nativeDir
        ).joinToString(":")
        val builder = ProcessBuilder(listOf(binary.absolutePath) + args)
            .redirectErrorStream(true)
        builder.environment()["LD_LIBRARY_PATH"] = libraryPath
        builder.environment()["TMPDIR"] = context.cacheDir.absolutePath
        builder.environment()["HOME"] = context.cacheDir.absolutePath
        val process = try {
            builder.start()
        } catch (t: Throwable) {
            throw TvSafeException("tv-safe converter could not start", t)
        }
        val output = StringBuilder()
        val reader = Thread {
            runCatching {
                process.inputStream.bufferedReader().forEachLine { line ->
                    synchronized(output) {
                        if (output.length < 8000) output.append(line).append('\n')
                    }
                }
            }
        }
        reader.isDaemon = true
        reader.start()
        val finished = try {
            process.waitFor(4, TimeUnit.HOURS)
        } catch (t: InterruptedException) {
            process.destroyForcibly()
            throw TvSafeException("tv-safe conversion was interrupted", t)
        }
        if (!finished) {
            process.destroyForcibly()
            throw TvSafeException("tv-safe conversion took too long")
        }
        reader.join(5000)
        val exitCode = process.exitValue()
        if (exitCode != 0) {
            val tail = synchronized(output) { output.toString() }.trim().takeLast(300)
            throw TvSafeException("tv-safe conversion failed (ffmpeg $exitCode): $tail")
        }
    }

    private fun saveToDownloads(context: Context, file: File): String {
        val mime = when (file.extension.lowercase()) {
            "mp4" -> "video/mp4"; "m4a" -> "audio/mp4"
            "srt" -> "application/x-subrip"; "vtt" -> "text/vtt"
            else -> "application/octet-stream"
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
            "tv-safe" in m -> "The video downloaded but could not be made TV-safe, so it was not saved. Press Try again — a file that would be silent on your TV is never saved."
            "private" in m -> "This video is private, so it cannot be downloaded."
            "unavailable" in m || "removed" in m -> "This video is deleted or unavailable."
            "country" in m || "region" in m -> "This video is blocked in your country."
            "sign in" in m || "age" in m -> "YouTube asked for sign-in for this video. Try again in a few minutes."
            else -> "Download could not finish. Check your internet and press Try again."
        }
    }
}
