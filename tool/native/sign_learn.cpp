// What the nets learn from: the places the reader finds and what it cuts out of them.
// Only for tool/dump_*.dart, not part of the app.
#include "../../android/app/src/main/cpp/sign_types.h"

using namespace signs;

extern "C" {

/// Writes x, y and radius of the red rings, or with [shapes] of the other places; gives
/// how many places.
__attribute__((visibility("default"))) int32_t navi_places(const uint8_t *y, const uint8_t *u, const uint8_t *v,
                                                           int32_t yStride, int32_t uvStride, int32_t uvStep,
                                                           int32_t width, int32_t height, int32_t shapes, float *out,
                                                           int32_t most) {
    const Frame f{y, u, v, width, height, yStride, uvStride, uvStep, 0};
    const Arch whole{{0, 0, width / 8 * 8, height / 8 * 8}, {}, 0};
    if (whole.outer.width() < 96 || whole.outer.height() < 96) return 0;
    int n = 0;
    for (const Place &p : shapes ? findShapes(f, whole) : findRings(redness(f, whole), whole.outer)) {
        if (n == most) break;
        out[n * 3] = p.x;
        out[n * 3 + 1] = p.y;
        out[n++ * 3 + 2] = p.radius;
    }
    return n;
}

/// Writes the patch a net sees of the place: 2 planes for a ring, 3 with [shape].
__attribute__((visibility("default"))) void navi_patch(const uint8_t *y, const uint8_t *u, const uint8_t *v,
                                                       int32_t yStride, int32_t uvStride, int32_t uvStep, int32_t width,
                                                       int32_t height, int32_t shape, float x, float atY, float radius,
                                                       float *out) {
    const Frame f{y, u, v, width, height, yStride, uvStride, uvStep, 0};
    const Place p{x, atY, radius, 1};
    shape ? colourPatch(f, p, out) : ringPatch(f, p, out);
}
}
