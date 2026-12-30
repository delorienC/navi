#include <algorithm>
#include <cmath>
#include <cstdlib>

#include "sign_types.h"

namespace signs {
namespace {

/// Smaller than this (pixels of the picture) a sign cannot be told from others.
constexpr int kLeast = 24;
/// The most places given back, of coloured signs and of white ones.
constexpr size_t kMostColoured = 36, kMostWhite = 14;

struct Planes {
    Plane red, yellow, blue, light;
};

/// One value for 4 x 4 pixels.
Planes planes(const Frame &f, const Arch &arch) {
    const Area &a = arch.outer, &g = arch.gap;
    const int w = a.width() / 4, h = a.height() / 4;
    Planes p;
    for (Plane *q : {&p.red, &p.yellow, &p.blue, &p.light}) q->w = w, q->h = h, q->of.resize(size_t(w) * h);
    const int s = f.uvStep;
    for (int y = 0; y < h; y++) {
        const int py = a.top + y * 4;
        const uint8_t *u0 = f.u + py / 2 * f.uvStride, *u1 = u0 + f.uvStride;
        const uint8_t *v0 = f.v + py / 2 * f.uvStride, *v1 = v0 + f.uvStride;
        const uint8_t *l0 = f.y + py * f.yStride, *l1 = l0 + 2 * f.yStride;
        const bool gap = py >= g.top && py < g.bottom;
        for (int x = 0; x < w; x++) {
            const int px = a.left + x * 4, c = px / 2 * s, to = y * w + x;
            if (gap && px >= g.left && px < g.right) continue;
            const int u = ((u0[c] + u0[c + s] + u1[c] + u1[c + s]) >> 2) - 128;
            const int v = ((v0[c] + v0[c + s] + v1[c] + v1[c + s]) >> 2) - 128;
            const int l = (l0[px] + l0[px + 2] + l1[px] + l1[px + 2]) >> 2;
            p.light.of[to] = uint8_t(l);
            if (v > 2) p.red.of[to] = forLight(v * 2 - std::abs(u), l);
            if (u < -4) p.yellow.of[to] = forLight(-u * 2 - std::abs(v) / 2, l);
            if (u > 4) p.blue.of[to] = forLight(u * 2 + std::min(0, v), l);
        }
    }
    return p;
}

/// The patches of one colour stronger than [bound] that are about as high as wide.
/// [reach]: how much larger than its colour the sign is.
void patches(const Plane &p, int bound, float reach, std::vector<Place> &found) {
    const int w = p.w, h = p.h;
    const uint8_t *of = p.of.data();
    std::vector<uint8_t> seen(size_t(w) * h);
    std::vector<int> stack;
    for (int start = 0; start < w * h; start++) {
        if (of[start] < bound || seen[start]) continue;
        int count = 0, left = w, right = 0, top = h, bottom = 0, sum = 0;
        stack.assign(1, start);
        seen[start] = 1;
        while (!stack.empty()) {
            const int i = stack.back(), x = i % w, y = i / w;
            stack.pop_back();
            count++;
            sum += of[i];
            left = std::min(left, x), right = std::max(right, x);
            top = std::min(top, y), bottom = std::max(bottom, y);
            for (int ny = std::max(0, y - 1); ny <= std::min(h - 1, y + 1); ny++) {
                for (int nx = std::max(0, x - 1); nx <= std::min(w - 1, x + 1); nx++) {
                    const int j = ny * w + nx;
                    if (seen[j] || of[j] < bound) continue;
                    seen[j] = 1;
                    stack.push_back(j);
                }
            }
        }
        const int wide = right - left + 1, high = bottom - top + 1, size = std::max(wide, high);
        if (size * 4 * reach < kLeast || size > std::min(w, h) * .6f) continue;
        const float shape = float(wide) / high;
        if (shape < .55f || shape > 1.7f || count < size * 1.6f) continue;
        found.push_back({(left + right + 1) * 2.f, (top + bottom + 1) * 2.f, size * 2 * reach,
                         float(sum) / count / 255 * std::min(shape, 1 / shape) *
                             std::min(1.f, count / (size * size * .25f))});
    }
}

/// Round light discs: every edge votes for the places one radius into the light.
void discs(const Plane &p, std::vector<Place> &found) {
    constexpr int kSmall = 3, kLarge = 8;
    Plane layer = p;
    for (float scale = 4; scale <= 8; scale *= 2) {
        const int w = layer.w, h = layer.h;
        if (std::min(w, h) < kLarge * 3) break;
        const uint8_t *of = layer.of.data();
        std::vector<uint8_t> votes(size_t(w) * h * (kLarge - kSmall + 1));
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                const int i = y * w + x, gx = of[i + 1] - of[i - 1], gy = of[i + w] - of[i - w];
                const int g2 = gx * gx + gy * gy;
                if (g2 < 20 * 20) continue;
                const float g = std::sqrt(float(g2)), dx = gx / g, dy = gy / g;
                for (int to : {1, -1}) {
                    for (int r = kSmall; r <= kLarge; r++) {
                        const int cx = nearest(x + dx * r * to), cy = nearest(y + dy * r * to);
                        if (cx < 1 || cy < 1 || cx >= w - 1 || cy >= h - 1) break;
                        uint8_t &v = votes[size_t(r - kSmall) * w * h + cy * w + cx];
                        if (v < 255) v++;
                    }
                }
            }
        }
        for (int r = kSmall; r <= kLarge; r++) {
            const uint8_t *plane = votes.data() + size_t(r - kSmall) * w * h;
            for (int i = w + 1; i < w * h - w - 1; i++) {
                const int v = plane[i];
                if (v < 3) continue;
                int sum = 0;
                bool top = true;
                for (int j = -w; j <= w; j += w) {
                    for (int k = -1; k <= 1; k++) {
                        const int n = plane[i + j + k];
                        sum += n;
                        if (n > v || (n == v && j + k < 0)) top = false;
                    }
                }
                // As a share of the edge a disc of this size has.
                const float share = sum / float(2 * M_PI * r);
                if (top && share > .55f) {
                    found.push_back({(i % w + .5f) * scale, (i / w + .5f) * scale, (r + .5f) * scale, share});
                }
            }
        }
        layer = half(layer);
    }
}

void apart(std::vector<Place> &found, size_t most, const Area &from, std::vector<Place> &out) {
    std::stable_sort(found.begin(), found.end(), [](auto &a, auto &b) { return a.score > b.score; });
    std::vector<Place> kept;
    for (const Place &r : found) {
        if (kept.size() == most) break;
        const bool same = std::any_of(kept.begin(), kept.end(), [&](const Place &k) {
            return std::max(std::abs(k.x - r.x), std::abs(k.y - r.y)) < r.radius * .25f &&
                   std::abs(k.radius / r.radius - 1) < .25f;
        });
        if (!same) kept.push_back(r);
    }
    for (const Place &r : kept) out.push_back({r.x + from.left, r.y + from.top, r.radius, r.score});
}

}  // namespace

/// Triangles, the octagon, discs and diamonds by their colour, the white discs that end
/// a ban by their round edge. What it is, the net decides.
std::vector<Place> findShapes(const Frame &f, const Arch &arch) {
    const Planes p = planes(f, arch);
    std::vector<Place> coloured, white, out;
    // Red with several bounds: a pale sign needs a low one, one before red bricks a high one.
    for (int bound : {13, 22, 36, 60}) patches(p.red, bound, 1.06f, coloured);
    // The yellow of a priority road is only the middle of the sign.
    for (int bound : {28, 50, 90}) patches(p.yellow, bound, 2, coloured);
    for (int bound : {40, 80}) patches(p.blue, bound, 1, coloured);
    discs(p.light, white);
    apart(coloured, kMostColoured, arch.outer, out);
    apart(white, kMostWhite, arch.outer, out);
    return out;
}

}  // namespace signs
