// What CameraFrames.kt calls. The planes are read where the camera has put them: no copy.
#include <jni.h>

#include <algorithm>
#include <array>

#include "sign_reader.h"

namespace {
constexpr int kMost = 80, kArch = 5;

/// The planes of a picture; null if one is too short for its size.
struct Planes {
    const uint8_t *y, *u, *v;

    static bool take(JNIEnv *env, jobject buffer, jlong least, const uint8_t *&to) {
        to = static_cast<const uint8_t *>(env->GetDirectBufferAddress(buffer));
        return to && env->GetDirectBufferCapacity(buffer) >= least;
    }
};
}  // namespace

extern "C" JNIEXPORT jfloatArray JNICALL Java_io_github_delorienc_navi_SignReader_look(
    JNIEnv *env, jobject, jobject y, jobject u, jobject v, jint yStride, jint uvStride, jint uvStep, jint width,
    jint height, jint rotation, jdoubleArray arch, jboolean all) {
    Planes p;
    const jlong uv = jlong(uvStride) * (height / 2 - 1) + jlong(width / 2 - 1) * uvStep + 1;
    if (width < 96 || height < 96 || uvStep < 1 || yStride < width || uvStride < (width / 2 - 1) * uvStep + 1 ||
        env->GetArrayLength(arch) != kArch ||
        !Planes::take(env, y, jlong(yStride) * (height - 1) + width, p.y) || !Planes::take(env, u, uv, p.u) ||
        !Planes::take(env, v, uv, p.v)) {
        return nullptr;
    }
    std::array<jdouble, kArch> where;
    env->GetDoubleArrayRegion(arch, 0, kArch, where.data());
    // First how bright and how sharp the picture is, then the looks.
    std::array<float, 2 + kMost * kNaviLook> out;
    int n;
    try {
        navi_sight(p.y, yStride, width, height, rotation, where.data(), out.data());
        n = navi_signs(p.y, p.u, p.v, yStride, uvStride, uvStep, width, height, rotation, where.data(), all,
                       out.data() + 2, kMost);
    } catch (...) {
        return nullptr;  // no memory left: this picture is not read
    }
    const jsize size = 2 + n * kNaviLook;
    jfloatArray answer = env->NewFloatArray(size);
    if (answer) env->SetFloatArrayRegion(answer, 0, size, out.data());
    return answer;
}
