package com.abbasbuddy.app
import android.app.Application
// Startup must never crash: the download engine (yt-dlp/FFmpeg native code)
// is initialised lazily on first download, not here. See Engine in Downloader.kt.
class AbbasBuddyApp : Application()
