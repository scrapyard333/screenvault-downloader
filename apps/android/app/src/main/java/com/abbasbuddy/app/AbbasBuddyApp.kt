package com.abbasbuddy.app
import android.app.Application
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
class AbbasBuddyApp : Application() {
    override fun onCreate() {
        super.onCreate()
        CoroutineScope(Dispatchers.IO).launch {
            runCatching { YoutubeDL.getInstance().init(this@AbbasBuddyApp) }
            runCatching { FFmpeg.getInstance().init(this@AbbasBuddyApp) }
        }
    }
}
