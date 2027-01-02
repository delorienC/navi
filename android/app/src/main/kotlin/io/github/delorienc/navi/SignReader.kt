package io.github.delorienc.navi

import android.util.Size
import androidx.camera.core.ImageProxy
import java.nio.ByteBuffer

/// Reads road signs in a picture, in C++ (src/main/cpp): on the phone this takes about a
/// tenth of the time it took in Dart.
object SignReader {
    /// Numbers about the picture, and per sign, see sign_reader.h.
    const val SIGHT = 3
    const val LOOK = 9
    private const val MOST_CUTS = 4
    private const val LEAST_RADIUS = 10f

    /// As in sign_photo.cpp.
    private const val GIVEN = .6

    init {
        System.loadLibrary("navi_signs")
    }

    /// First [SIGHT] numbers: how bright, how sharp and how grainy the picture is, then [LOOK] per sign, see
    /// sign_reader.h; null for a picture that cannot be read. [arch]: where to look.
    fun look(image: ImageProxy, rotation: Int, arch: DoubleArray, all: Boolean): FloatArray? {
        val (y, u, v) = image.planes
        if (y.pixelStride != 1 || u.pixelStride != v.pixelStride || u.rowStride != v.rowStride) return null
        return look(
            y.buffer, u.buffer, v.buffer, y.rowStride, u.rowStride, u.pixelStride,
            image.width, image.height, rotation, arch, all,
        )
    }

    private fun read(numbers: FloatArray, at: Int) =
        numbers[at + 5] >= .5f && numbers[at + 4] >= .4f && numbers[at + 2] >= LEAST_RADIUS

    /// Whether a sign in [numbers] can be read.
    fun worthwhile(numbers: FloatArray) = (SIGHT until numbers.size step LOOK).any { read(numbers, it) }

    /// Small pictures (RGBA) of what may be read in [numbers], as [look] gave them; null for
    /// all others, so that nothing else of the road leaves this place.
    fun cuts(image: ImageProxy, rotation: Int, numbers: FloatArray): List<ByteArray?> {
        val (y, u, v) = image.planes
        var left = MOST_CUTS
        return (SIGHT until numbers.size step LOOK).map {
            if (!read(numbers, it) || left-- <= 0) return@map null
            cut(
                y.buffer, u.buffer, v.buffer, y.rowStride, u.rowStride, u.pixelStride,
                image.width, image.height, rotation, numbers[it], numbers[it + 1], numbers[it + 2],
            )
        }
    }

    /// The size of the photo that [photo] writes.
    fun photoSize(width: Int, height: Int, rotation: Int): Size {
        val lies = rotation == 90 || rotation == 270
        return Size((if (lies) height else width) / 4 * 2, ((if (lies) width else height) * GIVEN).toInt() / 4 * 2)
    }

    /// The upright photo (NV21) with the road in coarse squares, into [out]. [numbers]: as [look]
    /// gave them.
    fun photo(image: ImageProxy, rotation: Int, arch: DoubleArray, numbers: FloatArray, out: ByteBuffer): Boolean {
        val (y, u, v) = image.planes
        return photo(
            y.buffer, u.buffer, v.buffer, y.rowStride, u.rowStride, u.pixelStride,
            image.width, image.height, rotation, arch, numbers, out,
        )
    }

    @Suppress("LongParameterList")
    private external fun photo(
        y: ByteBuffer, u: ByteBuffer, v: ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        arch: DoubleArray, looks: FloatArray, out: ByteBuffer,
    ): Boolean

    @Suppress("LongParameterList")
    private external fun cut(
        y: ByteBuffer, u: ByteBuffer, v: ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        atX: Float, atY: Float, radius: Float,
    ): ByteArray?

    @Suppress("LongParameterList")
    private external fun look(
        y: ByteBuffer, u: ByteBuffer, v: ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        arch: DoubleArray, all: Boolean,
    ): FloatArray?
}
