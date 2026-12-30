package io.github.delorienc.navi

import androidx.camera.core.ImageProxy

/// Reads road signs in a picture, in C++ (src/main/cpp): on the phone this takes about a
/// tenth of the time it took in Dart.
object SignReader {
    init {
        System.loadLibrary("navi_signs")
    }

    /// First how bright and how sharp the picture is, then seven numbers per sign, see
    /// sign_reader.h; null for a picture that cannot be read. [arch]: where to look.
    fun look(image: ImageProxy, rotation: Int, arch: DoubleArray, all: Boolean): FloatArray? {
        val (y, u, v) = image.planes
        if (y.pixelStride != 1 || u.pixelStride != v.pixelStride || u.rowStride != v.rowStride) return null
        return look(
            y.buffer, u.buffer, v.buffer, y.rowStride, u.rowStride, u.pixelStride,
            image.width, image.height, rotation, arch, all,
        )
    }

    @Suppress("LongParameterList")
    private external fun look(
        y: java.nio.ByteBuffer, u: java.nio.ByteBuffer, v: java.nio.ByteBuffer,
        yStride: Int, uvStride: Int, uvStep: Int, width: Int, height: Int, rotation: Int,
        arch: DoubleArray, all: Boolean,
    ): FloatArray?
}
