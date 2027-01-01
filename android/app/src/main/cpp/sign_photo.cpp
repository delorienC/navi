// The whole photo for the check page: half as large, and the road in it in coarse squares.
#include <vector>

#include "sign_reader.h"
#include "sign_types.h"

namespace {
/// The share of the upright picture from its top that Navi looks at (SignArch.given).
constexpr double kGiven = .6;

/// The edge of a square in pixels of the photo. A number plate 5 m ahead has letters
/// of about 15.
constexpr int kSquare = 32;

/// How far above the end of the road the squares begin (the phone may be tilted a little
/// more than it is known) and how wide they are there and
/// at the bottom (half), in shares of the long side.
constexpr double kAbove = .1, kFar = .1225, kNear = .42;

struct Rect {
    int left, top, right, bottom;
    bool holds(int x, int y) const { return x >= left && x < right && y >= top && y < bottom; }
};
}  // namespace

void navi_photo_size(int32_t width, int32_t height, int32_t rotation, int32_t *wide, int32_t *tall) {
    const bool lies = rotation == 90 || rotation == 270;
    *wide = (lies ? height : width) / 4 * 2;
    *tall = int((lies ? width : height) * kGiven) / 4 * 2;
}

void navi_photo(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride, int32_t uvStep,
                int32_t width, int32_t height, int32_t rotation, const double *arch, const float *looks, int32_t n,
                uint8_t *out) {
    int wide, tall;
    navi_photo_size(width, height, rotation, &wide, &tall);
    // From a place in the upright picture to the one in the sensor's, and back.
    auto sensor = [&](int ux, int uy, int w, int h, int &sx, int &sy) {
        sx = ux, sy = uy;
        if (rotation == 90) sx = uy, sy = h - 1 - ux;
        if (rotation == 180) sx = w - 1 - ux, sy = h - 1 - uy;
        if (rotation == 270) sx = w - 1 - uy, sy = ux;
    };
    for (int j = 0; j < tall; j++) {
        for (int i = 0; i < wide; i++) {
            int x, at;
            sensor(i * 2, j * 2, width, height, x, at);
            x = std::min(x / 2 * 2, width - 2), at = std::min(at / 2 * 2, height - 2);
            const uint8_t *p = y + at * yStride + x;
            out[j * wide + i] = uint8_t((p[0] + p[1] + p[yStride] + p[yStride + 1] + 2) / 4);
        }
    }
    uint8_t *colour = out + wide * tall;
    for (int j = 0; j < tall / 2; j++) {
        for (int i = 0; i < wide / 2; i++) {
            int x, at;
            sensor(i * 2, j * 2, width / 2, height / 2, x, at);
            const int from = at * uvStride + x * uvStep;
            colour[j * wide + i * 2] = v[from];
            colour[j * wide + i * 2 + 1] = u[from];
        }
    }

    const double whole = std::max<double>(wide, tall / kGiven);
    const double endX = wide / 2. + arch[5] * whole, endY = tall / kGiven / 2 + arch[6] * whole;

    // The signs and the plates below them stay clear. Lower than the end of the road it
    // may be a rear light: no more than the ring itself.
    std::vector<Rect> clear;
    for (int k = 0; k < n; k++) {
        const float *l = looks + k * kNaviLook;
        float ux = l[0], uy = l[1];
        if (rotation == 90) ux = height - l[1], uy = l[0];
        if (rotation == 180) ux = width - l[0], uy = height - l[1];
        if (rotation == 270) ux = l[1], uy = width - l[0];
        const float r = l[2] / 2, cx = ux / 2, cy = uy / 2;
        if (l[5] >= .5f && l[4] >= .4f) {
            clear.push_back({int(cx - 1.3f * r), int(cy - 1.3f * r), int(cx + 1.3f * r), int(cy + (cy < endY ? 3.5f : 1.3f) * r)});
        }
    }
    const double top = endY - kAbove * whole;
    for (int t = std::max(0, int(top) / kSquare * kSquare); t < tall; t += kSquare) {
        const double down = std::clamp((t + kSquare - top) / std::max(1., tall - top), 0., 1.);
        const double half = (kFar + (kNear - kFar) * down) * whole;
        const int first = std::max(0, int(endX - half)) / kSquare * kSquare;
        for (int l = first; l < std::min<double>(wide, endX + half); l += kSquare) {
            const int bottom = std::min(t + kSquare, tall), right = std::min(l + kSquare, wide);
            long light = 0, blue = 0, red = 0;
            for (int j = t; j < bottom; j++) {
                for (int i = l; i < right; i++) light += out[j * wide + i];
            }
            for (int j = t / 2; j < bottom / 2; j++) {
                for (int i = l; i < right; i += 2) red += colour[j * wide + i], blue += colour[j * wide + i + 1];
            }
            const int count = (bottom - t) * (right - l);
            auto kept = [&](int i, int j) {
                return std::any_of(clear.begin(), clear.end(), [&](const Rect &c) { return c.holds(i, j); });
            };
            for (int j = t; j < bottom; j++) {
                for (int i = l; i < right; i++) {
                    if (kept(i, j)) continue;
                    out[j * wide + i] = uint8_t(light / count);
                    uint8_t *c = colour + j / 2 * wide + i / 2 * 2;
                    c[0] = uint8_t(red * 4 / count), c[1] = uint8_t(blue * 4 / count);
                }
            }
        }
    }
}
