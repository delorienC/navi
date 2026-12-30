#include <algorithm>
#include <array>
#include <cmath>

#include "sign_types.h"

namespace signs {
namespace {

/// How far the picture reaches beyond the ring, as a share of its radius.
constexpr float kReach = 1.12f;
constexpr int kCells = kPatch * kPatch;

float smooth(const uint8_t *plane, int stride, int step, int w, int h, float x, float y) {
    const int x0 = std::clamp(int(x), 0, w - 2), y0 = std::clamp(int(y), 0, h - 2);
    const float ax = std::clamp(x - x0, 0.f, 1.f), ay = std::clamp(y - y0, 0.f, 1.f);
    const uint8_t *a = plane + y0 * stride + x0 * step, *b = a + stride;
    return (a[0] * (1 - ax) + a[step] * ax) * (1 - ay) + (b[0] * (1 - ax) + b[step] * ax) * ay;
}

/// The square around a place in cells: brightness, blue and red around 0, and the dark
/// and the light inside, without the few extremes.
struct Look {
    std::array<float, kCells> light, blue, red;
    float low, high;
};

/// [most]: looks per side of a cell. A few are enough to tell the shapes of a large sign.
void look(const Frame &f, const Place &p, bool blue, int most, Look &out) {
    const float cell = p.radius * 2 * kReach / kPatch;
    const int n = std::clamp(int(std::lround(cell)), 1, most), w = f.width / 2, h = f.height / 2;
    std::array<float, 480> inside;
    int count = 0;
    for (int j = 0; j < kPatch; j++) {
        for (int i = 0; i < kPatch; i++) {
            float sum = 0, reds = 0, blues = 0;
            for (int b = 0; b < n; b++) {
                for (int a = 0; a < n; a++) {
                    const float ux = (i + (a + .5f) / n - kPatch / 2) * cell;
                    const float uy = (j + (b + .5f) / n - kPatch / 2) * cell;
                    float dx = ux, dy = uy;
                    if (f.rotation == 90) dx = uy, dy = -ux;
                    if (f.rotation == 180) dx = -ux, dy = -uy;
                    if (f.rotation == 270) dx = -uy, dy = ux;
                    const float x = p.x + dx - .5f, y = p.y + dy - .5f;
                    sum += smooth(f.y, f.yStride, 1, f.width, f.height, x, y);
                    reds += smooth(f.v, f.uvStride, f.uvStep, w, h, x / 2 - .25f, y / 2 - .25f);
                    if (blue) blues += smooth(f.u, f.uvStride, f.uvStep, w, h, x / 2 - .25f, y / 2 - .25f);
                }
            }
            const int at = j * kPatch + i;
            out.light[at] = sum / (n * n);
            out.red[at] = reds / (n * n) - 128;
            out.blue[at] = blues / (n * n) - 128;
            const float x = i + .5f - kPatch / 2, y = j + .5f - kPatch / 2;
            if (x * x + y * y < 121 && count < int(inside.size())) inside[count++] = out.light[at];
        }
    }
    std::sort(inside.begin(), inside.begin() + count);
    out.low = inside[count / 25];
    out.high = inside[count - 1 - count / 25];
}

/// As a whole number of 0 to 255, as the net has learnt it.
float level(float v) { return std::clamp(std::round(v), 0.f, 255.f) / 255; }

}  // namespace

void ringPatch(const Frame &f, const Place &at, float *out) {
    Look l;
    look(f, at, false, 5, l);
    const float spread = std::max(8.f, l.high - l.low);
    for (int i = 0; i < kCells; i++) {
        out[i] = level(40 + (l.light[i] - l.low) / spread * 175);
        out[kCells + i] = level(l.red[i] * 300 / (l.high + 12));
    }
}

void colourPatch(const Frame &f, const Place &at, float *out) {
    Look l;
    look(f, at, true, 3, l);
    const float spread = std::max(8.f, l.high - l.low);
    for (int i = 0; i < kCells; i++) {
        out[i] = level(40 + (l.light[i] - l.low) / spread * 175);
        out[kCells + i] = level(128 + l.blue[i] * 200 / (l.high + 12));
        out[2 * kCells + i] = level(128 + l.red[i] * 200 / (l.high + 12));
    }
}

}  // namespace signs
