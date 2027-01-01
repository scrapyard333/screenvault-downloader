package com.abbasbuddy.app

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yausername.youtubedl_android.YoutubeDL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Abbas Buddy v1.8.0 — locked combined A+B Android UI
// (android-ui-preview/combine-a-b.webp), matched exactly:
// navy premium header with orange glow top-right, founder circular
// portrait, cream body, white cards, peach selected quality,
// orange download button, white bottom navigation.
// Download/TV-safe logic lives in Downloader.kt and is untouched here.

private val Navy = Color(0xFF0A1E3C)
private val NavyTop = Color(0xFF0D2650)
private val NavyDeep = Color(0xFF06142B)
private val NavyButton = Color(0xFF0B2247)
private val Orange = Color(0xFFF97316)
private val OrangeDeep = Color(0xFFF45D04)
private val OrangeLight = Color(0xFFFF9A3D)
private val Cream = Color(0xFFFFF6EC)
private val CreamTop = Color(0xFFFFF1DE)
private val PeachBorder = Color(0xFFF0DEC9)
private val PeachTrack = Color(0xFFFFE3C7)
private val InkMuted = Color(0xFF687386)
private val Success = Color(0xFF15803D)
private val SuccessBg = Color(0xFFE7F6EC)
private val ErrorRed = Color(0xFFDC2626)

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
        colorScheme = lightColorScheme(
            primary = Orange, onPrimary = Color.White,
            background = Cream, surface = Color.White,
            onBackground = Navy, onSurface = Navy,
            secondary = OrangeDeep, outline = PeachBorder
        ),
        content = content
    )
}

@Composable
fun App(sharedLink: String) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("abbas-buddy", Context.MODE_PRIVATE) }
    var tab by remember { mutableIntStateOf(0) }
    var url by remember { mutableStateOf(sharedLink) }
    var height by remember { mutableIntStateOf(prefs.getInt("height", 1080).coerceAtMost(1080)) }
    var mode by remember {
        mutableStateOf(runCatching { Mode.valueOf(prefs.getString("mode", "TV") ?: "TV") }
            .getOrDefault(Mode.TV))
    }
    var subtitles by remember { mutableStateOf(prefs.getBoolean("subs", true)) }
    var rights by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    var messageGood by remember { mutableStateOf(false) }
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
        if (busy) {
            messageGood = true
            message = "Added to queue — it will start after the current download."
            return
        }
        busy = true
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                Downloader.download(context, job, subtitles) { tick++ }
            }
            val i = jobs.indexOf(job); if (i >= 0) { jobs[i] = job }
            result.onSuccess {
                history.add(0, "${job.title} · ${job.height}p · ${job.mode.label}")
                saveHistory()
                messageGood = true
                message = "Done! Saved to Downloads → Abbas Buddy. TV-safe sound checked ✓"
            }.onFailure {
                job.state = "Failed"; job.detail = Downloader.friendlyError(it)
                messageGood = false; message = job.detail
            }
            val j = jobs.indexOf(job); if (j >= 0) { jobs[j] = job }
            busy = false
            jobs.firstOrNull { it.state == "Waiting" }?.let { startDownload(it) }
        }
    }

    val activeCount = jobs.count { it.state == "Waiting" || it.state == "Downloading" ||
        it.state.startsWith("Trying") || it.state.startsWith("Making") }

    fun pasteFromClipboard() {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        url = cm.primaryClip?.getItemAt(0)?.coerceToText(context)
            ?.toString()?.trim().orEmpty()
    }

    Scaffold(
        containerColor = Cream,
        bottomBar = { BottomNav(tab, activeCount) { tab = it } }
    ) { padding ->
        Column(
            Modifier.fillMaxSize().padding(padding)
                .background(Brush.verticalGradient(listOf(CreamTop, Cream, Color(0xFFFFFBF5))))
        ) {
            HeroHeader(compact = tab != 0, onBell = { tab = 4 })
            AnimatedVisibility(
                visible = message.isNotBlank(),
                enter = fadeIn() + expandVertically(),
                exit = fadeOut() + shrinkVertically()
            ) {
                Card(
                    Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 6.dp),
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = if (messageGood) SuccessBg else Color(0xFFFFF0E5)),
                    border = BorderStroke(
                        1.dp, if (messageGood) Color(0xFFBFE6CC) else PeachBorder)
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            if (messageGood) Icons.Filled.CheckCircle else Icons.Filled.Info,
                            contentDescription = null,
                            tint = if (messageGood) Success else OrangeDeep)
                        Spacer(Modifier.width(10.dp))
                        Text(message, Modifier.weight(1f), color = Navy,
                            fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        IconButton(onClick = { message = "" }) {
                            Icon(Icons.Filled.Close, contentDescription = "Dismiss", tint = InkMuted)
                        }
                    }
                }
            }
            AnimatedContent(
                targetState = tab,
                modifier = Modifier.weight(1f),
                transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(140)) },
                label = "tab"
            ) { current ->
                when (current) {
                    0 -> HomeTab(
                        url = url, onUrl = { url = it },
                        height = height,
                        onHeight = { height = it; prefs.edit().putInt("height", it).apply() },
                        mode = mode,
                        onMode = { mode = it; prefs.edit().putString("mode", it.name).apply() },
                        subtitles = subtitles,
                        onSubtitles = { subtitles = it; prefs.edit().putBoolean("subs", it).apply() },
                        rights = rights, onRights = { rights = it },
                        onPaste = { pasteFromClipboard() },
                        onDownload = {
                            val clean = url.trim()
                            when {
                                !clean.startsWith("http") -> {
                                    messageGood = false
                                    message = "Please paste a valid video link first."
                                }
                                !rights -> {
                                    messageGood = false
                                    message = "Please tick the permission box first."
                                }
                                else -> {
                                    val job = Job(url = clean, height = height, mode = mode)
                                    jobs.add(0, job); tab = 1; message = ""
                                    startDownload(job)
                                }
                            }
                        }
                    )
                    1 -> QueueTab(jobs, tick) { job ->
                        job.state = "Waiting"; job.progress = 0f; job.detail = ""
                        startDownload(job)
                    }
                    2 -> HistoryTab(history) { history.clear(); saveHistory() }
                    3 -> SettingsTab(height, mode) { ok, text ->
                        messageGood = ok; message = text
                    }
                    else -> HelpTab()
                }
            }
        }
    }
}

// Navy premium header: orange glow top-right, founder circular portrait,
// "Abbas Buddy / Paste. Choose. Download.", bell in a faint circle,
// headline with orange accents, wavy cream edge into the body —
// exactly as the locked combined A+B preview. Other tabs use the same
// header without the headline.
@Composable
private fun HeroHeader(compact: Boolean, onBell: () -> Unit) {
    Box(Modifier.fillMaxWidth()) {
        Canvas(Modifier.matchParentSize()) {
            drawRect(Brush.verticalGradient(listOf(NavyTop, Navy, NavyDeep)))
            // Orange glow, top-right corner.
            val glowCenter = Offset(size.width * 1.02f, -size.height * 0.12f)
            val glowRadius = size.width * 0.78f
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        Orange.copy(alpha = 0.55f),
                        Orange.copy(alpha = 0.18f),
                        Color.Transparent
                    ),
                    center = glowCenter, radius = glowRadius
                ),
                radius = glowRadius, center = glowCenter
            )
            // Subtle darker navy sweep, bottom-right.
            drawCircle(
                color = NavyDeep.copy(alpha = 0.35f),
                radius = size.width * 0.55f,
                center = Offset(size.width * 0.98f, size.height * 1.08f)
            )
            // Wavy cream edge where the header meets the cream body.
            val wave = Path().apply {
                moveTo(0f, size.height * 0.90f)
                cubicTo(
                    size.width * 0.30f, size.height * 0.76f,
                    size.width * 0.62f, size.height * 0.99f,
                    size.width, size.height * 0.87f
                )
                lineTo(size.width, size.height)
                lineTo(0f, size.height)
                close()
            }
            drawPath(wave, CreamTop)
        }
        Column(
            Modifier.fillMaxWidth()
                .padding(start = 20.dp, end = 20.dp, top = 16.dp,
                    bottom = if (compact) 30.dp else 36.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                // Frameless founder portrait: plain mipmap PNG only. Never
                // load the adaptive-icon XML in Compose — that crashed
                // v1.5.3 on open.
                Image(
                    painterResource(R.mipmap.ic_launcher_foreground),
                    contentDescription = "Abbas Buddy founder portrait",
                    modifier = Modifier.size(62.dp).clip(CircleShape)
                        .border(2.5.dp, Orange, CircleShape),
                    contentScale = ContentScale.Crop
                )
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text("Abbas Buddy", color = Color.White, fontSize = 24.sp,
                        fontWeight = FontWeight.ExtraBold)
                    Text(
                        buildAnnotatedString {
                            val dot = SpanStyle(color = Orange, fontWeight = FontWeight.Bold)
                            append("Paste"); withStyle(dot) { append(".") }
                            append(" Choose"); withStyle(dot) { append(".") }
                            append(" Download"); withStyle(dot) { append(".") }
                        },
                        color = Color(0xFFC7D3E8), fontSize = 14.sp
                    )
                }
                Box(
                    Modifier.size(42.dp).clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.06f))
                        .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
                        .clickable { onBell() }
                        .semantics { contentDescription = "Help" },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Notifications, contentDescription = null,
                        tint = Color.White, modifier = Modifier.size(20.dp))
                    Box(
                        Modifier.align(Alignment.TopEnd)
                            .offset(x = (-9).dp, y = 9.dp)
                            .size(8.dp).clip(CircleShape).background(Orange)
                            .border(1.dp, Navy, CircleShape)
                    )
                }
            }
            if (!compact) {
                Spacer(Modifier.height(20.dp))
                Text(
                    buildAnnotatedString {
                        append("Your video, in the ")
                        withStyle(SpanStyle(color = OrangeLight,
                            textDecoration = TextDecoration.Underline)) { append("quality") }
                        append("\n")
                        withStyle(SpanStyle(color = OrangeLight)) {
                            append("your screen deserves.")
                        }
                    },
                    color = Color.White, fontSize = 28.sp,
                    fontWeight = FontWeight.ExtraBold, lineHeight = 35.sp
                )
            }
        }
    }
}

// White bottom navigation: Home (orange, pill indicator on top),
// Queue, History, Settings, Help — exactly as the preview.
@Composable
private fun BottomNav(tab: Int, queueBadge: Int, onTab: (Int) -> Unit) {
    Surface(color = Color.White, shadowElevation = 12.dp) {
        Column(Modifier.navigationBarsPadding()) {
            HorizontalDivider(color = PeachBorder)
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp)) {
                listOf(
                    "Home" to Icons.Filled.Download,
                    "Queue" to Icons.Filled.Layers,
                    "History" to Icons.Filled.History,
                    "Settings" to Icons.Filled.Settings,
                    "Help" to Icons.Filled.Help
                ).forEachIndexed { i, (label, icon) ->
                    val selected = tab == i
                    Column(
                        Modifier.weight(1f).clip(RoundedCornerShape(12.dp))
                            .clickable { onTab(i) }
                            .semantics { contentDescription = label }
                            .padding(vertical = 4.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Box(
                            Modifier.width(30.dp).height(4.dp)
                                .clip(RoundedCornerShape(50))
                                .background(if (selected) Orange else Color.Transparent)
                        )
                        Spacer(Modifier.height(4.dp))
                        BadgedBox(badge = {
                            if (i == 1 && queueBadge > 0) {
                                Badge(containerColor = Orange) {
                                    Text("$queueBadge", color = Color.White, fontSize = 10.sp)
                                }
                            }
                        }) {
                            Icon(icon, contentDescription = null,
                                tint = if (selected) Orange else Color(0xFF33415E),
                                modifier = Modifier.size(24.dp))
                        }
                        Text(label, fontSize = 11.sp,
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
                            color = if (selected) OrangeDeep else InkMuted)
                    }
                }
            }
        }
    }
}

@Composable
private fun SectionTitle(step: String, circleColor: Color, title: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(27.dp).clip(CircleShape).background(circleColor),
            contentAlignment = Alignment.Center) {
            Text(step, color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
        }
        Spacer(Modifier.width(10.dp))
        Text(title, color = Navy, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp)
    }
}

@Composable
private fun HomeTab(
    url: String, onUrl: (String) -> Unit,
    height: Int, onHeight: (Int) -> Unit,
    mode: Mode, onMode: (Mode) -> Unit,
    subtitles: Boolean, onSubtitles: (Boolean) -> Unit,
    rights: Boolean, onRights: (Boolean) -> Unit,
    onPaste: () -> Unit, onDownload: () -> Unit
) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp)
    ) {
        Spacer(Modifier.height(6.dp))
        SectionTitle("1", Orange, "Paste link")
        Spacer(Modifier.height(10.dp))
        OutlinedTextField(
            value = url, onValueChange = onUrl,
            modifier = Modifier.fillMaxWidth()
                .semantics { contentDescription = "Video link" },
            placeholder = { Text("Paste YouTube link here", color = Color(0xFF9AA3B2)) },
            leadingIcon = {
                Icon(Icons.Filled.Link, contentDescription = null, tint = InkMuted)
            },
            trailingIcon = {
                IconButton(onClick = onPaste) {
                    Icon(Icons.Filled.ContentPaste,
                        contentDescription = "Paste from clipboard", tint = InkMuted)
                }
            },
            shape = RoundedCornerShape(14.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = Orange, unfocusedBorderColor = Color(0xFFE7D8C4),
                focusedTextColor = Navy, unfocusedTextColor = Navy,
                cursorColor = Orange,
                focusedContainerColor = Color.White, unfocusedContainerColor = Color.White
            ),
            singleLine = true
        )
        Spacer(Modifier.height(10.dp))
        Button(
            onClick = onPaste,
            Modifier.fillMaxWidth().height(52.dp),
            shape = RoundedCornerShape(13.dp),
            colors = ButtonDefaults.buttonColors(containerColor = NavyButton)
        ) {
            Icon(Icons.Filled.ContentPaste, contentDescription = null,
                modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(9.dp))
            Text("Paste from clipboard", fontWeight = FontWeight.Bold, fontSize = 15.sp)
        }

        Spacer(Modifier.height(22.dp))
        SectionTitle("2", Navy, "Choose quality")
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            QualityCard(1080, "Best for TV", height == 1080, Modifier.weight(1f)) { onHeight(1080) }
            QualityCard(720, null, height == 720, Modifier.weight(1f)) { onHeight(720) }
        }
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            QualityCard(480, null, height == 480, Modifier.weight(1f)) { onHeight(480) }
            QualityCard(360, null, height == 360, Modifier.weight(1f)) { onHeight(360) }
        }

        Spacer(Modifier.height(12.dp))
        TvModeCard(mode == Mode.TV) { onMode(Mode.TV) }
        Spacer(Modifier.height(10.dp))
        // The other two existing download types, same white-card style,
        // kept compact so the preview layout above stays exact.
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CompactModeCard(Mode.MAX, "Maximum quality", Icons.Filled.AutoAwesome,
                mode == Mode.MAX, Modifier.weight(1f)) { onMode(Mode.MAX) }
            CompactModeCard(Mode.AUDIO, "Audio only", Icons.Filled.MusicNote,
                mode == Mode.AUDIO, Modifier.weight(1f)) { onMode(Mode.AUDIO) }
        }

        Spacer(Modifier.height(10.dp))
        Card(
            colors = CardDefaults.cardColors(containerColor = Color.White),
            shape = RoundedCornerShape(16.dp),
            border = BorderStroke(1.dp, PeachBorder)
        ) {
            Column(Modifier.padding(horizontal = 12.dp, vertical = 4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Subtitles, contentDescription = null, tint = OrangeDeep)
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text("Subtitles", color = Navy, fontWeight = FontWeight.Bold,
                            fontSize = 14.sp)
                        Text("Separate file when available", color = InkMuted, fontSize = 11.sp)
                    }
                    Switch(subtitles, onSubtitles,
                        colors = SwitchDefaults.colors(
                            checkedThumbColor = Color.White, checkedTrackColor = Orange,
                            uncheckedThumbColor = Color.White,
                            uncheckedTrackColor = Color(0xFFD8DEE9),
                            uncheckedBorderColor = Color.Transparent))
                }
                HorizontalDivider(color = PeachBorder)
                Row(
                    Modifier.fillMaxWidth().clickable { onRights(!rights) }
                        .padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Checkbox(rights, onRights,
                        colors = CheckboxDefaults.colors(
                            checkedColor = Orange, checkmarkColor = Color.White,
                            uncheckedColor = InkMuted))
                    Text("I own this video or have permission to save it offline.",
                        color = InkMuted, fontSize = 12.5.sp)
                }
            }
        }

        Spacer(Modifier.height(14.dp))
        Box(
            Modifier.fillMaxWidth().height(58.dp)
                .shadow(10.dp, RoundedCornerShape(16.dp),
                    ambientColor = Orange, spotColor = Orange)
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.horizontalGradient(listOf(OrangeLight, OrangeDeep)))
                .clickable { onDownload() }
                .semantics { contentDescription = "Step 3, download" },
            contentAlignment = Alignment.Center
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.Download, contentDescription = null, tint = Color.White)
                Spacer(Modifier.width(10.dp))
                Text("3 · Download", color = Color.White, fontSize = 18.sp,
                    fontWeight = FontWeight.ExtraBold)
            }
        }
        Spacer(Modifier.height(22.dp))
    }
}

// Quality card exactly as the preview: selected is peach with an orange
// check circle top-right, unselected is white with an empty radio.
@Composable
private fun QualityCard(height: Int, hint: String?, selected: Boolean,
                        modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier.height(76.dp).clip(RoundedCornerShape(16.dp))
            .background(
                if (selected) Brush.horizontalGradient(
                    listOf(Color(0xFFFFE7CC), Color(0xFFFFBE82)))
                else Brush.horizontalGradient(listOf(Color.White, Color.White))
            )
            .border(1.5.dp, if (selected) Orange else PeachBorder, RoundedCornerShape(16.dp))
            .clickable { onClick() }
            .semantics { contentDescription = "${height}p" + (hint?.let { ", $it" } ?: "") }
            .padding(14.dp)
    ) {
        Column(Modifier.align(Alignment.CenterStart)) {
            Text("${height}p", color = Navy, fontSize = 25.sp,
                fontWeight = FontWeight.ExtraBold)
            if (hint != null) {
                Text(hint, color = Navy.copy(alpha = 0.7f), fontSize = 12.sp)
            }
        }
        if (selected) {
            Box(
                Modifier.align(Alignment.TopEnd).size(22.dp).clip(CircleShape)
                    .background(Orange),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.Check, contentDescription = "Selected",
                    tint = Color.White, modifier = Modifier.size(13.dp))
            }
        } else {
            Box(
                Modifier.align(Alignment.TopEnd).size(20.dp).clip(CircleShape)
                    .border(1.5.dp, Color(0xFFC9CEDA), CircleShape)
            )
        }
    }
}

@Composable
private fun RadioDot(selected: Boolean, size: Int = 22) {
    Box(
        Modifier.size(size.dp).clip(CircleShape)
            .border(2.dp, if (selected) Orange else Color(0xFFC9CEDA), CircleShape),
        contentAlignment = Alignment.Center
    ) {
        if (selected) {
            Box(Modifier.size((size / 2).dp).clip(CircleShape).background(Orange))
        }
    }
}

// "TV-compatible MP4" white card with navy icon tile, orange
// "★ Recommended" badge and orange radio — exactly as the preview.
@Composable
private fun TvModeCard(selected: Boolean, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().height(68.dp).clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .border(1.5.dp, if (selected) Orange else PeachBorder, RoundedCornerShape(16.dp))
            .clickable { onClick() }
            .semantics { contentDescription = Mode.TV.label }
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier.size(40.dp).clip(RoundedCornerShape(11.dp)).background(NavyButton),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Filled.Tv, contentDescription = null, tint = Color.White,
                modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.width(10.dp))
        Text(Mode.TV.label, Modifier.weight(1f), color = Navy,
            fontWeight = FontWeight.Bold, fontSize = 14.sp, maxLines = 1,
            overflow = TextOverflow.Ellipsis)
        Box(
            Modifier.clip(RoundedCornerShape(50))
                .background(Brush.horizontalGradient(listOf(OrangeLight, OrangeDeep)))
                .padding(horizontal = 8.dp, vertical = 4.dp)
        ) {
            Text("★ Recommended", color = Color.White, fontSize = 10.sp,
                fontWeight = FontWeight.Bold, maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        RadioDot(selected)
    }
}

@Composable
private fun CompactModeCard(mode: Mode, shortLabel: String, icon: ImageVector,
                            selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Row(
        modifier.height(54.dp).clip(RoundedCornerShape(14.dp))
            .background(Color.White)
            .border(1.5.dp, if (selected) Orange else PeachBorder, RoundedCornerShape(14.dp))
            .clickable { onClick() }
            .semantics { contentDescription = mode.label }
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = OrangeDeep,
            modifier = Modifier.size(19.dp))
        Spacer(Modifier.width(6.dp))
        Text(shortLabel, Modifier.weight(1f), color = Navy,
            fontWeight = FontWeight.Bold, fontSize = 12.sp, lineHeight = 14.sp)
        RadioDot(selected, size = 18)
    }
}

@Composable
private fun EmptyState(icon: ImageVector, title: String, hint: String) {
    Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(84.dp).clip(CircleShape).background(Color(0xFFFFEEDD)),
                contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = null, tint = OrangeDeep,
                    modifier = Modifier.size(40.dp))
            }
            Spacer(Modifier.height(16.dp))
            Text(title, color = Navy, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold,
                textAlign = TextAlign.Center)
            Spacer(Modifier.height(6.dp))
            Text(hint, color = InkMuted, fontSize = 14.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun ScreenTitle(title: String, subtitle: String) {
    Text(title, color = Navy, fontSize = 23.sp, fontWeight = FontWeight.ExtraBold)
    Text(subtitle, color = InkMuted, fontSize = 13.sp)
}

@Composable
private fun QueueTab(jobs: List<Job>, tick: Int, onRetry: (Job) -> Unit) {
    @Suppress("UNUSED_EXPRESSION") tick
    if (jobs.isEmpty()) {
        EmptyState(Icons.Filled.Queue, "Nothing downloading yet",
            "Paste a link on Home and it will appear here with live progress.")
        return
    }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp)
    ) {
        item {
            ScreenTitle("Queue",
                "One download at a time — each one TV-checked before it finishes.")
        }
        items(jobs, key = { it.id }) { job ->
            val working = job.state == "Downloading" || job.state.startsWith("Trying") ||
                job.state.startsWith("Making")
            val animated by animateFloatAsState(job.progress.coerceIn(0f, 1f),
                tween(350), label = "progress")
            Card(
                colors = CardDefaults.cardColors(containerColor = Color.White),
                shape = RoundedCornerShape(20.dp),
                border = BorderStroke(1.dp, PeachBorder)
            ) {
                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(
                            progress = { if (job.state == "Completed") 1f else animated },
                            modifier = Modifier.size(62.dp),
                            color = when (job.state) {
                                "Completed" -> Success
                                "Failed" -> ErrorRed
                                else -> Orange
                            },
                            trackColor = PeachTrack, strokeWidth = 6.dp,
                            strokeCap = StrokeCap.Round
                        )
                        Icon(
                            when (job.state) {
                                "Completed" -> Icons.Filled.Check
                                "Failed" -> Icons.Filled.Close
                                "Waiting" -> Icons.Filled.Schedule
                                else -> Icons.Filled.Download
                            },
                            contentDescription = job.state, tint = Navy,
                            modifier = Modifier.size(24.dp)
                        )
                    }
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(job.title, color = Navy, fontWeight = FontWeight.Bold,
                            maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("Up to ${job.height}p · ${job.mode.label}",
                            color = InkMuted, fontSize = 12.sp)
                        Text(
                            when {
                                job.state == "Making TV-safe…" ->
                                    "Making TV-safe… checking picture + sound"
                                working && job.detail.isNotBlank() -> job.detail
                                else -> job.state
                            },
                            color = when (job.state) {
                                "Completed" -> Success
                                "Failed" -> ErrorRed
                                else -> OrangeDeep
                            },
                            fontSize = 13.sp, fontWeight = FontWeight.SemiBold
                        )
                        if (working) {
                            LinearProgressIndicator(
                                progress = { animated },
                                Modifier.fillMaxWidth().height(6.dp)
                                    .clip(RoundedCornerShape(50)),
                                color = Orange, trackColor = PeachTrack,
                                strokeCap = StrokeCap.Round
                            )
                        }
                        if (job.state == "Failed") {
                            if (job.detail.isNotBlank())
                                Text(job.detail, color = InkMuted, fontSize = 12.sp)
                            Spacer(Modifier.height(4.dp))
                            Button(onClick = { onRetry(job) },
                                shape = RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Orange)) {
                                Icon(Icons.Filled.Refresh, contentDescription = null,
                                    modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp)); Text("Try again")
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HistoryTab(history: List<String>, onClear: () -> Unit) {
    if (history.isEmpty()) {
        EmptyState(Icons.Filled.History, "No downloads yet",
            "Finished videos will appear here, saved in Downloads → Abbas Buddy.")
        return
    }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp)
    ) {
        item {
            ScreenTitle("History", "${history.size} finished · all TV-safe checked")
        }
        items(history) { h ->
            Card(
                colors = CardDefaults.cardColors(containerColor = Color.White),
                shape = RoundedCornerShape(18.dp),
                border = BorderStroke(1.dp, PeachBorder)
            ) {
                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(42.dp).clip(CircleShape).background(SuccessBg),
                        contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = Success)
                    }
                    Spacer(Modifier.width(12.dp))
                    Text(h, Modifier.weight(1f), color = Navy, fontSize = 14.sp)
                    Box(Modifier.clip(RoundedCornerShape(50)).background(SuccessBg)
                        .padding(horizontal = 8.dp, vertical = 3.dp)) {
                        Text("TV-safe ✓", color = Success, fontSize = 10.sp,
                            fontWeight = FontWeight.ExtraBold)
                    }
                }
            }
        }
        item {
            OutlinedButton(onClick = onClear, shape = RoundedCornerShape(14.dp),
                border = BorderStroke(1.5.dp, PeachBorder),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = InkMuted)) {
                Icon(Icons.Filled.Delete, contentDescription = null)
                Spacer(Modifier.width(8.dp)); Text("Clear history")
            }
        }
    }
}

@Composable
private fun SettingsTab(height: Int, mode: Mode, onMessage: (Boolean, String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var updating by remember { mutableStateOf(false) }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp)
    ) {
        item {
            ScreenTitle("Settings",
                "Simple by design — nothing here can break your downloads.")
        }
        item {
            SettingsCard(Icons.Filled.Folder, "Where videos save",
                "Downloads → Abbas Buddy folder on this phone. Copy to TV by USB, or play from the phone.")
        }
        item {
            SettingsCard(Icons.Filled.Tv, "Your default",
                "${height}p · ${mode.label}. Change it any time on the Home screen — it is remembered.")
        }
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = Color.White),
                shape = RoundedCornerShape(20.dp),
                border = BorderStroke(1.dp, PeachBorder)
            ) {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Filled.Refresh, contentDescription = null, tint = OrangeDeep)
                        Spacer(Modifier.width(10.dp))
                        Text("Download engine", color = Navy, fontWeight = FontWeight.ExtraBold,
                            fontSize = 16.sp)
                    }
                    Text("If YouTube changes and downloads start failing, update the engine here. " +
                        "Your videos and settings stay safe.", color = InkMuted, fontSize = 13.sp)
                    Button(
                        onClick = {
                            updating = true
                            scope.launch {
                                val ok = withContext(Dispatchers.IO) {
                                    Engine.ensure(context)
                                    runCatching {
                                        YoutubeDL.getInstance().updateYoutubeDL(
                                            context, YoutubeDL.UpdateChannel._STABLE)
                                    }.isSuccess
                                }
                                updating = false
                                onMessage(ok, if (ok) "Download engine is up to date."
                                    else "Engine update could not finish. Check internet and try again.")
                            }
                        },
                        enabled = !updating,
                        modifier = Modifier.fillMaxWidth().height(52.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Orange)
                    ) {
                        if (updating) {
                            CircularProgressIndicator(Modifier.size(20.dp), color = Color.White,
                                strokeWidth = 2.5.dp)
                            Spacer(Modifier.width(10.dp)); Text("Updating…")
                        } else Text("Update download engine", fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
        item {
            SettingsCard(Icons.Filled.Favorite, "Made for you",
                "Abbas Buddy works completely on this phone. No laptop, no QR code, no pairing. " +
                    "Version 1.8.0 · wonderful UI, same TV-safe promise.")
        }
    }
}

@Composable
private fun SettingsCard(icon: ImageVector, title: String, body: String) {
    Card(
        colors = CardDefaults.cardColors(containerColor = Color.White),
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, PeachBorder)
    ) {
        Row(Modifier.padding(18.dp)) {
            Box(Modifier.size(44.dp).clip(CircleShape).background(Color(0xFFFFEEDD)),
                contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = null, tint = OrangeDeep)
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Text(title, color = Navy, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
                Spacer(Modifier.height(3.dp))
                Text(body, color = InkMuted, fontSize = 13.sp, lineHeight = 18.sp)
            }
        }
    }
}

@Composable
private fun HelpTab() {
    val faqs = listOf(
        Triple(Icons.Filled.Download, "How do I download?",
            "Copy a YouTube link, open Abbas Buddy, paste it, keep 1080p TV-compatible MP4, " +
                "tick the box and press Download. That is all."),
        Triple(Icons.Filled.Folder, "Where is my video?",
            "In your phone's Downloads folder, inside the Abbas Buddy folder. " +
                "You can copy it to a TV by USB."),
        Triple(Icons.Filled.Tv, "Which quality for TV?",
            "1080p TV-compatible MP4 is best for most TVs, LCDs and older screens. " +
                "Use 720p for smaller files. Every mode is TV-safe — sound is checked before finishing."),
        Triple(Icons.Filled.Refresh, "A video failed. What now?",
            "Check your internet and press Try again. Abbas Buddy automatically tries other ways. " +
                "Private, deleted or country-blocked videos cannot be downloaded."),
        Triple(Icons.Filled.Share, "Share a video to Abbas Buddy",
            "In YouTube, tap Share and choose Abbas Buddy — the link arrives ready to download.")
    )
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp)
    ) {
        item {
            ScreenTitle("Help", "Plain answers, no technical words.")
        }
        items(faqs) { (icon, q, a) -> SettingsCard(icon, q, a) }
    }
}
