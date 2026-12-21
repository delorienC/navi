package io.github.delorienc.navi

import android.media.AudioManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Mutes the streams the speech recogniser beeps on while it starts listening,
/// so the microphone mode does not beep at every restart. Dart decides when:
/// never while Navi itself speaks (the voice uses the music stream).
class MainActivity : FlutterActivity() {
    private val streams = intArrayOf(
        AudioManager.STREAM_MUSIC,
        AudioManager.STREAM_NOTIFICATION,
        AudioManager.STREAM_SYSTEM,
    )
    private val mutedByUs = mutableListOf<Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/beep_mute")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "mute" -> { mute(); result.success(null) }
                    "unmute" -> { unmute(); result.success(null) }
                    else -> result.notImplemented()
                }
            }
    }

    private fun mute() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || mutedByUs.isNotEmpty()) return
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        for (stream in streams) {
            try {
                if (audio.isStreamMute(stream)) continue // the user muted it: leave it
                audio.adjustStreamVolume(stream, AudioManager.ADJUST_MUTE, 0)
                mutedByUs.add(stream)
            } catch (_: SecurityException) {
                // Do-not-disturb forbids it for this stream: skip it.
            }
        }
    }

    private fun unmute() {
        if (mutedByUs.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        for (stream in mutedByUs) {
            try {
                audio.adjustStreamVolume(stream, AudioManager.ADJUST_UNMUTE, 0)
            } catch (_: SecurityException) {
            }
        }
        mutedByUs.clear()
    }

    override fun onPause() {
        unmute() // never leave the phone muted
        super.onPause()
    }
}
