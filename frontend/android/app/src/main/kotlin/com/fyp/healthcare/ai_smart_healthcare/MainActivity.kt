package com.fyp.healthcare.ai_smart_healthcare

import android.content.Context
import android.media.AudioManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is needed for the fingerprint / face lock (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private var muted = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // "Hey Health": silence the speech recogniser's start beep while the app waits for the wake phrase.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/wake_beep").setMethodCallHandler { call, result ->
            if (call.method == "mute") {
                setMuted(call.arguments as? Boolean ?: false)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun setMuted(on: Boolean) {
        if (on == muted || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val direction = if (on) AudioManager.ADJUST_MUTE else AudioManager.ADJUST_UNMUTE
        for (stream in intArrayOf(AudioManager.STREAM_MUSIC, AudioManager.STREAM_NOTIFICATION, AudioManager.STREAM_SYSTEM)) {
            try {
                am.adjustStreamVolume(stream, direction, 0)
            } catch (e: Exception) {
                // Do Not Disturb can block changing the notification sound: ignore.
            }
        }
        muted = on
    }

    // Never leave the phone's sound off when the app goes to the background or closes.
    override fun onPause() {
        setMuted(false)
        super.onPause()
    }

    override fun onDestroy() {
        setMuted(false)
        super.onDestroy()
    }
}
