package com.abbasbuddy.app

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yausername.youtubedl_android.YoutubeDL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val Cream = Color(0xFFFFF8F0)
private val Ink = Color(0xFF1B1712)
private val Accent = Color(0xFFC2410C)
private val Navy = Color(0xFF1E3A5F)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val shared = intent?.takeIf { it.action == Intent.ACTION_SEND }
            ?.getStringExtra(Intent.EXTRA_TEXT)?.trim().orEmpty()
        setContent { AbbasBuddyTheme { App(shared) } }
    }
}

@Composable
fun AbbasBuddyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = lightColorScheme(primary = Accent, onPrimary = Color.White,
            background = Cream, surface = Color.White, onBackground = Ink, onSurface = Ink),
        content = content
    )
}

@Composable
fun App(sharedLink: String) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("abbas-buddy", Context.MODE_PRIVATE) }
    var tab by remember { mutableStateOf(0) }
    var url by remember { mutableStateOf(sharedLink) }
    var height by remember { mutableIntStateOf(prefs.getInt("height", 1080)) }
    var mode by remember { mutableStateOf(runCatching { Mode.valueOf(prefs.getString("mode", "TV") ?: "TV") }.getOrDefault(Mode.TV)) }
    var subtitles by remember { mutableStateOf(prefs.getBoolean("subs", true)) }
    var rights by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    val jobs = remember { mutableStateListOf<Job>() }
    val history = remember {
        mutableStateListOf<String>().apply {
            addAll((prefs.getString("history", "") ?: "").split("\n").filter { it.isNotBlank() })
        }
    }
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var tick by remember { mutableIntStateOf(0) }

    fun saveHistory() { prefs.edit().putString("history", history.joinToString("\n")).apply() }
    fun startDownload(job: Job) {
        if (busy) { message = "Added to queue — it will start after the current download."; return }
        busy = true
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                Downloader.download(context, job, subtitles) { tick++ }
            }
            // progress callbacks mutate job; force recomposition via list touch
            val i = jobs.indexOf(job); if (i >= 0) { jobs[i] = job }
            result.onSuccess {
                history.add(0, "${job.title} · ${job.height}p · ${job.mode.label}")
                saveHistory(); message = "Done! Saved to Downloads → Abbas Buddy."
            }.onFailure {
                job.state = "Failed"; job.detail = Downloader.friendlyError(it); message = job.detail
            }
            val j = jobs.indexOf(job); if (j >= 0) { jobs[j] = job }
            busy = false
            jobs.firstOrNull { it.state == "Waiting" }?.let { startDownload(it) }
        }
    }

    Scaffold(
        containerColor = Cream,
        bottomBar = {
            NavigationBar(containerColor = Color.White) {
                listOf("Download" to Icons.Filled.Download, "Queue" to Icons.Filled.List,
                    "History" to Icons.Filled.History, "Settings" to Icons.Filled.Settings,
                    "Help" to Icons.Filled.Help).forEachIndexed { i, (label, icon) ->
                    NavigationBarItem(selected = tab == i, onClick = { tab = i },
                        icon = { Icon(icon, label) }, label = { Text(label, fontSize = 11.sp) })
                }
            }
        }
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            // Frameless founder portrait (plain drawable PNG). Never load the
            // adaptive-icon XML in Compose: that crashed v1.5.3 on open.
            Row(Modifier.fillMaxWidth().padding(16.dp).clip(RoundedCornerShape(24.dp))
                    .background(Brush.horizontalGradient(listOf(Navy, Accent)))
                    .padding(horizontal = 18.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Abbas Buddy", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Black)
                    Text("Paste. Choose. Download.", color = Color(0xFFFFE8D6), fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold)
                    Text("Private downloader · v1.7.0", color = Color.White.copy(alpha = 0.75f), fontSize = 12.sp)
                }
                Image(painterResource(R.mipmap.ic_launcher_foreground), contentDescription = "Abbas Buddy",
                    modifier = Modifier.size(74.dp).clip(RoundedCornerShape(18.dp)),
                    contentScale = ContentScale.Crop)
            }
            if (message.isNotBlank()) {
                Card(Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                    colors = CardDefaults.cardColors(containerColor = Color(0xFFFFE8D6))) {
                    Text(message, Modifier.padding(14.dp), fontWeight = FontWeight.SemiBold)
                }
                Spacer(Modifier.height(10.dp))
            }
            when (tab) {
                0 -> LazyColumn(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    item {
                        Text("Your video, in the quality\nyour screen deserves.",
                            fontSize = 30.sp, fontWeight = FontWeight.Black, lineHeight = 34.sp)
                        Spacer(Modifier.height(6.dp))
                        Text("Three easy steps: paste a link, choose the quality, and download. " +
                            "Files are saved on this phone, ready for your TV.", color = Color.DarkGray)
                    }
                    item {
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White),
                            shape = RoundedCornerShape(20.dp)) {
                            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                Text("1 · Paste link", fontWeight = FontWeight.Black, color = Accent)
                                OutlinedTextField(url, { url = it }, Modifier.fillMaxWidth(),
                                    placeholder = { Text("Paste YouTube link here") }, singleLine = false)
                                OutlinedButton(onClick = {
                                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                                    url = cm.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()?.trim().orEmpty()
                                }) { Icon(Icons.Filled.ContentPaste, null); Spacer(Modifier.width(8.dp)); Text("Paste from clipboard") }
                                Text("2 · Choose quality", fontWeight = FontWeight.Black, color = Accent)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    modifier = Modifier.fillMaxWidth()) {
                                    listOf(2160, 1440, 1080, 720).forEach { h ->
                                        FilterChip(height == h, { height = h
                                            prefs.edit().putInt("height", h).apply() },
                                            label = { Text("${h}p" + if (h == 1080) " ★" else "", fontWeight = FontWeight.Bold) })
                                    }
                                }
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    listOf(480, 360).forEach { h ->
                                        FilterChip(height == h, { height = h
                                            prefs.edit().putInt("height", h).apply() },
                                            label = { Text("${h}p" + if (h == 1080) " ★" else "", fontWeight = FontWeight.Bold) })
                                    }
                                }
                                Mode.entries.forEach { m ->
                                    val selected = mode == m
                                    val desc = when (m) {
                                        Mode.TV -> "Best for TV, LCD and older screens · up to 1080p · H.264 + AAC sound"
                                        Mode.MAX -> "Highest TV-safe picture, up to 1080p · same safe MP4, never silent on TV"
                                        Mode.AUDIO -> "Sound only · small M4A file"
                                    }
                                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                            .background(if (selected) Color(0xFFFFE8D6) else Color(0xFFFFFBF5))
                                            .border(1.5.dp, if (selected) Accent else Color(0xFFE7DDD2), RoundedCornerShape(16.dp))
                                            .clickable { mode = m; prefs.edit().putString("mode", m.name).apply() }
                                            .padding(horizontal = 10.dp, vertical = 8.dp),
                                        verticalAlignment = Alignment.CenterVertically) {
                                        RadioButton(selected, { mode = m
                                            prefs.edit().putString("mode", m.name).apply() })
                                        Column {
                                            Text(m.label + if (m == Mode.TV) "  ★ Recommended" else "",
                                                fontWeight = FontWeight.Bold)
                                            Text(desc, color = Color.DarkGray, fontSize = 12.sp)
                                        }
                                    }
                                }
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Switch(subtitles, { subtitles = it
                                        prefs.edit().putBoolean("subs", it).apply() })
                                    Spacer(Modifier.width(10.dp)); Text("Subtitles as a separate file when available")
                                }
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Checkbox(rights, { rights = it })
                                    Text("I own this video or have permission to save it offline.",
                                        fontSize = 13.sp)
                                }
                                Button(onClick = {
                                    val clean = url.trim()
                                    if (!clean.startsWith("http")) { message = "Please paste a valid video link first."; return@Button }
                                    if (!rights) { message = "Please tick the permission box first."; return@Button }
                                    val job = Job(url = clean, height = height, mode = mode)
                                    jobs.add(0, job); tab = 1; message = ""
                                    startDownload(job)
                                }, Modifier.fillMaxWidth().height(56.dp),
                                    shape = RoundedCornerShape(16.dp)) {
                                    Icon(Icons.Filled.Download, null); Spacer(Modifier.width(8.dp))
                                    Text("3 · Download", fontSize = 17.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                    item { Spacer(Modifier.height(20.dp)) }
                }
                1 -> if (jobs.isEmpty()) EmptyText("Nothing downloading yet.\nPaste a link in Download.")
                    else LazyColumn(Modifier.padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        items(jobs, key = { it.id }) { job ->
                            @Suppress("UNUSED_EXPRESSION") tick
                            Card(colors = CardDefaults.cardColors(containerColor = Color.White),
                                shape = RoundedCornerShape(18.dp)) {
                                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Text(job.title, fontWeight = FontWeight.Bold)
                                    Text("Up to ${job.height}p · ${job.mode.label} · ${job.state}",
                                        color = Color.Gray, fontSize = 13.sp)
                                    if (job.state == "Downloading" || job.state.startsWith("Trying") || job.state.startsWith("Making"))
                                        LinearProgressIndicator(progress = { job.progress }, Modifier.fillMaxWidth())
                                    if (job.detail.isNotBlank()) Text(job.detail, fontSize = 13.sp)
                                    if (job.state == "Failed") Button(onClick = {
                                        job.state = "Waiting"; job.progress = 0f; startDownload(job)
                                    }) { Text("Try again") }
                                }
                            }
                        }
                    }
                2 -> if (history.isEmpty()) EmptyText("No completed downloads yet.")
                    else LazyColumn(Modifier.padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        items(history) { h ->
                            Card(colors = CardDefaults.cardColors(containerColor = Color.White),
                                shape = RoundedCornerShape(16.dp)) {
                                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Filled.CheckCircle, null, tint = Color(0xFF15803D))
                                    Spacer(Modifier.width(10.dp)); Text(h)
                                }
                            }
                        }
                        item {
                            OutlinedButton(onClick = { history.clear(); saveHistory() }) {
                                Text("Clear history") }
                        }
                    }
                3 -> Column(Modifier.padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("Settings", fontSize = 24.sp, fontWeight = FontWeight.Black)
                    Text("Downloads are saved to: Downloads → Abbas Buddy")
                    Text("Default quality: ${height}p · ${mode.label}")
                    var updating by remember { mutableStateOf(false) }
                    Button(onClick = {
                        updating = true
                        scope.launch {
                            val ok = withContext(Dispatchers.IO) {
                                Engine.ensure(context)
                                runCatching {
                                    YoutubeDL.getInstance().updateYoutubeDL(context,
                                        YoutubeDL.UpdateChannel._STABLE)
                                }.isSuccess
                            }
                            updating = false
                            message = if (ok) "Download engine is up to date."
                                      else "Engine update could not finish. Check internet and try again."
                        }
                    }, enabled = !updating) {
                        Text(if (updating) "Updating…" else "Update download engine") }
                    Text("Abbas Buddy works completely on this phone. No laptop, no QR code, no pairing.",
                        color = Color.DarkGray)
                }
                else -> LazyColumn(Modifier.padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    item { Text("Help", fontSize = 24.sp, fontWeight = FontWeight.Black) }
                    items(listOf(
                        "How do I download?" to "Copy a YouTube link, open Abbas Buddy, paste it, keep 1080p TV-compatible MP4, tick the box and press Download.",
                        "Where is my video?" to "In your phone's Downloads folder, inside the Abbas Buddy folder. You can copy it to a TV by USB.",
                        "Which quality for TV?" to "1080p TV-compatible MP4 is best for most TVs, LCDs and older screens. Use 720p for smaller files.",
                        "A video failed. What now?" to "Check your internet and press Try again. Abbas Buddy automatically tries other ways. Private, deleted or country-blocked videos cannot be downloaded.",
                        "Share a video to Abbas Buddy" to "In YouTube, tap Share and choose Abbas Buddy — the link arrives ready to download."
                    )) { (q, a) ->
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White),
                            shape = RoundedCornerShape(16.dp)) {
                            Column(Modifier.padding(16.dp)) {
                                Text(q, fontWeight = FontWeight.Bold); Spacer(Modifier.height(4.dp))
                                Text(a, color = Color.DarkGray)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun EmptyText(text: String) {
    Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
        Text(text, color = Color.Gray)
    }
}
