package io.github.delorienc.navi

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi

/// Lets the speech recogniser hear through a connected Bluetooth headset.
///
/// The recogniser is another app, so Navi cannot choose its microphone. But
/// Android gives every app the headset's microphone while the "communication
/// device" is a headset. It keeps that choice only for an app in communication
/// mode that plays something, hence the silent sound. In this mode music and
/// Navi's voice also go through the call channel of the headset; without the
/// mode they would be silent, because the music channel rests meanwhile.
///
/// Held as long as the microphone is on: switching for every listening would
/// swallow the first words. Needs no Bluetooth permission. Android 12 and later;
/// before that the microphone of the phone stays in use.
class HeadsetMic(context: Context, private val onChange: (Boolean) -> Unit) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val main = Handler(Looper.getMainLooper())
    private var wanted = false
    private var visible = false
    private var held = false
    private var told = false
    private var silence: AudioTrack? = null

    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) = update()
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) = update()
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private val changed = AudioManager.OnCommunicationDeviceChangedListener { tell() }

    init {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audio.registerAudioDeviceCallback(devices, main)
            audio.addOnCommunicationDeviceChangedListener(main::post, changed)
        }
    }

    fun want(on: Boolean) {
        wanted = on
        update()
    }

    /// In the background the recogniser hears nothing: the headset gets its good sound back.
    fun show(on: Boolean) {
        visible = on
        update()
    }

    fun close() {
        want(false)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        audio.unregisterAudioDeviceCallback(devices)
        audio.removeOnCommunicationDeviceChangedListener(changed)
    }

    private fun update() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val headset = if (wanted && visible) headset() else null
        try {
            if (headset != null) hold(headset) else release()
        } catch (_: RuntimeException) {
            release() // the microphone of the phone still works
        }
        tell()
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun headset() =
        audio.availableCommunicationDevices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun hold(headset: AudioDeviceInfo) {
        if (held) return
        held = true
        silence = silentSound().also { it.play() }
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        if (!audio.setCommunicationDevice(headset)) release()
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun release() {
        if (!held) return
        held = false
        audio.clearCommunicationDevice()
        audio.mode = AudioManager.MODE_NORMAL
        silence?.release()
        silence = null
    }

    /// One second of nothing, again and again.
    private fun silentSound(): AudioTrack {
        val rate = 8000
        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(rate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(rate * 2)
            .build()
        track.write(ShortArray(rate), 0, rate)
        track.setLoopPoints(0, rate, -1)
        return track
    }

    /// Says which microphone is really used, not which one is wanted.
    private fun tell() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val now = held && audio.communicationDevice?.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO
        if (now == told) return
        told = now
        onChange(now)
    }
}
