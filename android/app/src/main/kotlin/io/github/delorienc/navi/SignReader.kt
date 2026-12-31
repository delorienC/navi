package io.github.delorienc.navi

import androidx.camera.core.ImageProxy

/// Reads road signs in a picture, in C++ (src/main/cpp): on the phone this takes about a
/// tenth of the time it took in Dart.
object SignReader {
    /// Numbers about the picture, and per sign, see sign_reader.h.
    const val SIGHT = 3
    const val LOOK = 9
    private const val MOST_CUTS = 4
    private const val LEAST_RADIUS = 10f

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

    /// Small pictures (RGBA) of what may be read in [numbers], as [look] gave them; null for
    /// all others, so that nothing else of the road leaves this place.
    fun cuts(image: ImageProxy, rotation: Int, numbers: FloatArray): List<ByteArray?> {
        val (y, u, v) = image.planes
        var left = MOST_CUTS
        return (SIGHT until numbers.size step LOOK).map {
            val read = numbers[it + 5] >= .5f && numbers[it + 4] >= .4f && numbers[it + 2] >= LEAST_RADIUS
            if (!read || left-- <= 0) return@map null
            cut(
                y.buffer, u.buffer, v.buffer, y.rowStride, u.rowStride, u.pixelStride,
                image.width, image.height, rotation, numbers[it], numbers[it + 1], numbers[it + 2],
            )
        }
    }

    @Suppress("LongParameterList")
    private external fun cut(
        y: java.nio.ByteBuffer, u: java.nio.ByteBuffer, v: java.nio.ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        atX: Float, atY: Float, radius: Float,
    ): ByteArray?

    @Suppress("LongParameterList")
    private external fun look(
        y: java.nio.ByteBuffer, u: java.nio.ByteBuffer, v: java.nio.ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        arch: DoubleArray, all: Boolean,
    ): FloatArray?
}
