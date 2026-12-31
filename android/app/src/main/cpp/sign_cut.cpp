// The small picture of a sign that the driver sees when checking it after the drive.
#include "sign_reader.h"
#include "sign_types.h"

using namespace signs;

namespace {
/// From the middle of the sign up and to the sides, in half widths of it: no more of the
/// road than needed. Below it there is room for a plate.
constexpr float kAround = 1.5f;

uint8_t level(float v) { return uint8_t(std::clamp(v + .5f, 0.f, 255.f)); }
}  // namespace

void navi_cut(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride, int32_t uvStep,
              int32_t width, int32_t height, int32_t rotation, float atX, float atY, float radius, uint8_t *out) {
    const float cell = radius * 2 * kAround / kNaviCutWide;
    for (int j = 0; j < kNaviCutTall; j++) {
        for (int i = 0; i < kNaviCutWide; i++, out += 4) {
            const float ux = (i + .5f) * cell - radius * kAround, uy = (j + .5f) * cell - radius * kAround;
            float dx = ux, dy = uy;
            if (rotation == 90) dx = uy, dy = -ux;
            if (rotation == 180) dx = -ux, dy = -uy;
            if (rotation == 270) dx = -uy, dy = ux;
            const float px = atX + dx, py = atY + dy;
            const bool beside = px < 0 || py < 0 || px >= width || py >= height;
            const float l = beside ? 0 : smooth(y, yStride, 1, width, height, px - .5f, py - .5f);
            const float x2 = px / 2 - .5f, y2 = py / 2 - .5f;
            const float b = beside ? 0 : smooth(u, uvStride, uvStep, width / 2, height / 2, x2, y2) - 128;
            const float r = beside ? 0 : smooth(v, uvStride, uvStep, width / 2, height / 2, x2, y2) - 128;
            out[0] = level(l + 1.402f * r);
            out[1] = level(l - .344f * b - .714f * r);
            out[2] = level(l + 1.772f * b);
            out[3] = 255;
        }
    }
}
