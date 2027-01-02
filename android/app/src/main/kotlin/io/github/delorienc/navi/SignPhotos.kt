package io.github.delorienc.navi

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.SystemClock
import androidx.camera.core.ImageProxy
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean

/// The whole photos of the last pictures with a sign, only in memory: Dart asks for the one
/// it wants when the sign is out of view. The camera thread only copies; a thread of its
/// own makes the JPEG, and while it is busy no other photo is taken.
class SignPhotos {
    private val worker = Executors.newSingleThreadExecutor {
        Thread(it, "sign-photos").apply { priority = Thread.MIN_PRIORITY }
    }
    private val busy = AtomicBoolean()
    private val kept = LinkedHashMap<Int, ByteArray>()
    private var raw: ByteBuffer? = null
    private var next = 0
    private var last = 0L

    /// On the camera thread. Gives the number of the photo, null if none was taken.
    fun take(image: ImageProxy, rotation: Int, arch: DoubleArray, numbers: FloatArray): Int? {
        val now = SystemClock.elapsedRealtime()
        if (!SignReader.worthwhile(numbers) || now - last < EVERY_MS || !busy.compareAndSet(false, true)) return null
        val size = SignReader.photoSize(image.width, image.height, rotation)
        val bytes = size.width * size.height * 3 / 2
        val to = raw?.takeIf { it.capacity() == bytes } ?: ByteBuffer.allocateDirect(bytes).also { raw = it }
        if (!SignReader.photo(image, rotation, arch, numbers, to)) {
            busy.set(false)
            return null
        }
        last = now
        val id = ++next
        try {
            worker.execute { encode(id, to, size.width, size.height) }
        } catch (_: RejectedExecutionException) {
            busy.set(false)
            return null
        }
        return id
    }

    private fun encode(id: Int, from: ByteBuffer, width: Int, height: Int) {
        try {
            val data = ByteArray(from.capacity())
            from.duplicate().apply { rewind() }.get(data)
            val out = ByteArrayOutputStream(data.size / 8)
            YuvImage(data, ImageFormat.NV21, width, height, null).compressToJpeg(Rect(0, 0, width, height), QUALITY, out)
            synchronized(kept) {
                kept[id] = out.toByteArray()
                while (kept.size > MOST) kept.remove(kept.keys.first())
            }
        } catch (_: RuntimeException) {
            // without the photo there is still the small picture
        } finally {
            busy.set(false)
        }
    }

    fun get(id: Int): ByteArray? = synchronized(kept) { kept[id] }

    fun clear() = synchronized(kept) { kept.clear() }

    private companion object {
        const val EVERY_MS = 400L
        const val MOST = 16
        const val QUALITY = 80
    }
}
