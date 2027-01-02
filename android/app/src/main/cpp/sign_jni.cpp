// What CameraFrames.kt calls. The planes are read where the camera has put them: no copy.
#include <jni.h>

#include <algorithm>
#include <array>

#include "sign_reader.h"

namespace {
constexpr int kMost = 80, kArch = 7;

/// The planes of a picture; null if one is too short for its size.
struct Planes {
    const uint8_t *y, *u, *v;

    static bool take(JNIEnv *env, jobject buffer, jlong least, const uint8_t *&to) {
        to = static_cast<const uint8_t *>(env->GetDirectBufferAddress(buffer));
        return to && env->GetDirectBufferCapacity(buffer) >= least;
    }

    bool all(JNIEnv *env, jobject yOf, jobject uOf, jobject vOf, jint yStride, jint uvStride, jint uvStep, jint width,
             jint height) {
        const jlong uv = jlong(uvStride) * (height / 2 - 1) + jlong(width / 2 - 1) * uvStep + 1;
        return width >= 96 && height >= 96 && uvStep >= 1 && yStride >= width &&
               uvStride >= (width / 2 - 1) * uvStep + 1 &&
               take(env, yOf, jlong(yStride) * (height - 1) + width, y) && take(env, uOf, uv, u) &&
               take(env, vOf, uv, v);
    }
};
}  // namespace

extern "C" JNIEXPORT jfloatArray JNICALL Java_io_github_delorienc_navi_SignReader_look(
    JNIEnv *env, jobject, jobject y, jobject u, jobject v, jint yStride, jint uvStride, jint uvStep, jint width,
    jint height, jint rotation, jdoubleArray arch, jboolean all) {
    Planes p;
    if (env->GetArrayLength(arch) != kArch ||
        !p.all(env, y, u, v, yStride, uvStride, uvStep, width, height)) {
        return nullptr;
    }
    std::array<jdouble, kArch> where;
    env->GetDoubleArrayRegion(arch, 0, kArch, where.data());
    // First how good the picture is, then the looks.
    std::array<float, kNaviSight + kMost * kNaviLook> out;
    int n;
    try {
        navi_sight(p.y, p.v, yStride, uvStride, uvStep, width, height, rotation, where.data(), out.data());
        n = navi_signs(p.y, p.u, p.v, yStride, uvStride, uvStep, width, height, rotation, where.data(), all,
                       out.data() + kNaviSight, kMost);
    } catch (...) {
        return nullptr;  // no memory left: this picture is not read
    }
    const jsize size = kNaviSight + n * kNaviLook;
    jfloatArray answer = env->NewFloatArray(size);
    if (answer) env->SetFloatArrayRegion(answer, 0, size, out.data());
    return answer;
}

extern "C" JNIEXPORT jboolean JNICALL Java_io_github_delorienc_navi_SignReader_photo(
    JNIEnv *env, jobject, jobject y, jobject u, jobject v, jint yStride, jint uvStride, jint uvStep, jint width,
    jint height, jint rotation, jdoubleArray arch, jfloatArray looks, jobject out) {
    Planes p;
    int32_t wide, tall;
    navi_photo_size(width, height, rotation, &wide, &tall);
    auto *to = static_cast<uint8_t *>(env->GetDirectBufferAddress(out));
    if (env->GetArrayLength(arch) != kArch || !to || env->GetDirectBufferCapacity(out) < jlong(wide) * tall * 3 / 2 ||
        !p.all(env, y, u, v, yStride, uvStride, uvStep, width, height)) {
        return false;
    }
    std::array<jdouble, kArch> where;
    env->GetDoubleArrayRegion(arch, 0, kArch, where.data());
    std::array<float, kMost * kNaviLook> signs;
    const jsize numbers = std::min<jsize>(env->GetArrayLength(looks) - kNaviSight, signs.size());
    if (numbers > 0) env->GetFloatArrayRegion(looks, kNaviSight, numbers, signs.data());
    try {
        navi_photo(p.y, p.u, p.v, yStride, uvStride, uvStep, width, height, rotation, where.data(), signs.data(),
                   std::max<jsize>(0, numbers) / kNaviLook, to);
    } catch (...) {
        return false;
    }
    return true;
}

extern "C" JNIEXPORT jbyteArray JNICALL Java_io_github_delorienc_navi_SignReader_cut(
    JNIEnv *env, jobject, jobject y, jobject u, jobject v, jint yStride, jint uvStride, jint uvStep, jint width,
    jint height, jint rotation, jfloat atX, jfloat atY, jfloat radius) {
    Planes p;
    if (!p.all(env, y, u, v, yStride, uvStride, uvStep, width, height)) return nullptr;
    std::array<uint8_t, kNaviCutWide * kNaviCutTall * 4> out;
    navi_cut(p.y, p.u, p.v, yStride, uvStride, uvStep, width, height, rotation, atX, atY, radius, out.data());
    jbyteArray answer = env->NewByteArray(out.size());
    if (answer) env->SetByteArrayRegion(answer, 0, out.size(), reinterpret_cast<const jbyte *>(out.data()));
    return answer;
}
