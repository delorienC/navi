package io.github.delorienc.navi

import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.net.ConnectivityManager
import android.os.BatteryManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Mutes the streams the speech recogniser beeps on (notification events) while
/// the microphone listens, so it does not beep at every restart. Dart decides
/// when. The music stream, which Navi's voice and the driver's music use, is
/// never touched.
class MainActivity : FlutterActivity() {
    private val streams = intArrayOf(
        AudioManager.STREAM_NOTIFICATION,
        AudioManager.STREAM_SYSTEM,
    )
    private val mutedByUs = mutableListOf<Int>()
    private var headset: HeadsetMic? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(CameraFrames()) // channel "navi/camera"
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/beep_mute")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "mute" -> { mute(); result.success(null) }
                    "unmute" -> { unmute(); result.success(null) }
                    else -> result.notImplemented()
                }
            }
        val headsetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/headset_mic")
        val mic = HeadsetMic(applicationContext) { headsetChannel.invokeMethod("used", it) }
        headset = mic
        headsetChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "use" -> { mic.want(true); result.success(null) }
                "release" -> { mic.want(false); result.success(null) }
                else -> result.notImplemented()
            }
        }
        // Which folder is safe for the test log depends on the version.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "sdk") result.success(Build.VERSION.SDK_INT) else result.notImplemented()
            }
        // The battery of the whole phone; an app is not told its own share.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/battery")
            .setMethodCallHandler { call, result ->
                if (call.method == "read") result.success(battery()) else result.notImplemented()
            }
        // Road data is loaded without asking only if the connection costs nothing.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "navi/road_data")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "unmetered" -> {
                        val net = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
                        result.success(net.activeNetworkInfo?.isConnected == true && !net.isActiveNetworkMetered)
                    }
                    "noBackup" -> result.success(null) // allowBackup is off
                    else -> result.notImplemented()
                }
            }
    }

    private fun battery(): Map<String, Any?> {
        val manager = getSystemService(BATTERY_SERVICE) as BatteryManager
        // The system keeps the last message: nothing stays registered.
        val now = applicationContext.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        return mapOf(
            "percent" to manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
            "chargeUah" to manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER),
            "currentUa" to manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW),
            "milliVolt" to now?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0),
            "tenthsCelsius" to now?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0),
            "plugged" to ((now?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0),
        )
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

    /// Back on the map leaves Navi running, like the home button: closing the window
    /// would end the guidance.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    /// From Android 13 on the system would close the window by itself: Flutter always
    /// gets the back key, and what it does not use ends up above.
    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) = super.setFrameworkHandlesBack(true)

    override fun onStart() {
        super.onStart()
        headset?.show(true)
    }

    override fun onStop() {
        headset?.show(false)
        super.onStop()
    }

    override fun onDestroy() {
        headset?.close()
        headset = null
        super.onDestroy()
    }

    override fun onPause() {
        unmute() // never leave the phone muted
        super.onPause()
    }
}
