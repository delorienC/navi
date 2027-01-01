// The door to the reader of road signs, for Kotlin (sign_jni.cpp) and the tests.
#pragma once
#include <cstdint>

extern "C" {

/// Numbers per look: x, y and radius in pixels of the y plane, the sign (1 to 13: the
/// limit 10 to 130, from 100: the others in the order of SeenSign), how sure that is,
/// how likely it is a sign at all, how wide it is for its height, what the plate below it
/// says (its kind * 100000 + its value, see Plate; -1: not looked at) and how sure that is.
constexpr int kNaviLook = 9;

/// Looks for signs and writes at most [most] looks to [out]; gives how many. [arch] has
/// the numbers of SignArch, or is null for the whole picture. [all]: not only limits.
__attribute__((visibility("default"))) int32_t navi_signs(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride,
                   int32_t uvStep, int32_t width, int32_t height, int32_t rotation, const double *arch, int32_t all,
                   float *out, int32_t most);

/// Numbers that [navi_sight] tells.
constexpr int kNaviSight = 3;

/// How bright the picture is (0 to 255), how sharp (0 to 1; -1: nothing to tell it by) and
/// how much its red differs from place to place (grain in the dark), where signs are
/// looked for.
__attribute__((visibility("default"))) void navi_sight(const uint8_t *y, const uint8_t *v, int32_t yStride, int32_t uvStride, int32_t uvStep,
                int32_t width, int32_t height, int32_t rotation, const double *arch, float *out);

/// The size of the small picture of a sign.
constexpr int kNaviCutWide = 192, kNaviCutTall = 288;

/// Writes the small upright picture (RGBA) of the sign at [x], [y] with the plate below it.
__attribute__((visibility("default"))) void navi_cut(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride,
              int32_t uvStep, int32_t width, int32_t height, int32_t rotation, float atX, float atY, float radius,
              uint8_t *out);

/// The size of the whole photo of a picture that is [width] x [height] large, upright.
__attribute__((visibility("default"))) void navi_photo_size(int32_t width, int32_t height, int32_t rotation,
                                                            int32_t *wide, int32_t *tall);

/// Writes the upright photo (NV21, half as large) of the part where signs are looked for.
/// The road ahead is in coarse squares, so that number plates there cannot be read; at
/// the sides they may be. The signs in [looks] (n
/// times [kNaviLook] numbers) stay as they are.
__attribute__((visibility("default"))) void navi_photo(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride,
                int32_t uvStep, int32_t width, int32_t height, int32_t rotation, const double *arch,
                const float *looks, int32_t n, uint8_t *out);
}
