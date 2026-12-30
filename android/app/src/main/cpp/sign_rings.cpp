#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>

#include "sign_types.h"

namespace signs {
namespace {

/// The radii looked for in each layer, in its pixels. A layer is half as large as the
/// one before, so four of them reach from 20 to 300 pixels of the picture.
constexpr int kSmall = 5, kLarge = 10, kLayers = 4;
/// The most places looked at closely, and the most given back.
constexpr size_t kMostCentres = 160, kMostRings = 24;
constexpr int kRays = 32;

struct Directions {
    std::array<float, kRays> x, y;
    Directions() {
        for (int k = 0; k < kRays; k++) {
            x[k] = std::cos(2 * M_PI * k / kRays);
            y[k] = std::sin(2 * M_PI * k / kRays);
        }
    }
};
const Directions kDirs;

/// Where the outer edges of a ring point to: every edge votes for the places one radius
/// further into the red.
std::vector<int> centres(const Plane &p) {
    const int w = p.w, h = p.h;
    const uint8_t *red = p.of.data();
    std::vector<uint16_t> votes(size_t(w) * h);
    for (int y = 1; y < h - 1; y++) {
        for (int x = 1; x < w - 1; x++) {
            const int i = y * w + x;
            const int gx = red[i + 1] - red[i - 1], gy = red[i + w] - red[i - w];
            const int g2 = gx * gx + gy * gy;
            if (g2 < 24 * 24) continue;
            const float g = std::sqrt(float(g2)), dx = gx / g, dy = gy / g;
            for (int r = kSmall; r <= kLarge; r++) {
                const int cx = nearest(x + dx * r), cy = nearest(y + dy * r);
                if (cx < 0 || cy < 0 || cx >= w || cy >= h) break;
                votes[cy * w + cx]++;
            }
        }
    }
    // The votes of a ring lie close together, not all on one place.
    std::vector<std::pair<int, int>> best;  // votes, place
    for (int y = 1; y < h - 1; y++) {
        for (int x = 1; x < w - 1; x++) {
            const int i = y * w + x, v = votes[i];
            if (v < 5) continue;
            int sum = 0;
            bool top = true;
            for (int j = -w; j <= w; j += w) {
                for (int k = -1; k <= 1; k++) {
                    const int n = votes[i + j + k];
                    sum += n;
                    if (n > v || (n == v && j + k < 0)) top = false;
                }
            }
            if (top && sum >= 22) best.emplace_back(sum, i);
        }
    }
    std::stable_sort(best.begin(), best.end(), [](auto &a, auto &b) { return a.first > b.first; });
    if (best.size() > kMostCentres) best.resize(kMostCentres);
    std::vector<int> out;
    for (auto &b : best) out.push_back(b.second);
    return out;
}

float at(const Plane &p, float x, float y) {
    if (x < 0 || y < 0) return 0;
    const int xi = int(x), yi = int(y);
    if (xi >= p.w - 1 || yi >= p.h - 1) return 0;
    const float ax = x - xi, ay = y - yi;
    const uint8_t *a = p.of.data() + yi * p.w + xi, *b = a + p.w;
    return (a[0] * (1 - ax) + a[1] * ax) * (1 - ay) + (b[0] * (1 - ax) + b[1] * ax) * ay;
}

/// How much a ring with this middle and radius is there, 0 to 1.
float like(const Plane &p, float x, float y, float r, int step) {
    float good = 0;
    for (int k = 0; k < kRays; k += step) {
        const float dx = kDirs.x[k] * r, dy = kDirs.y[k] * r;
        const float ring = at(p, x + dx * .87f, y + dy * .87f);
        if (ring < 14) continue;
        const float outside = at(p, x + dx * 1.18f, y + dy * 1.18f), inside = at(p, x + dx * .58f, y + dy * .58f);
        // Each side counts for itself: a red neighbour hides only the outside.
        if (ring > inside) good += .6f * (ring - inside) / ring;
        if (ring > outside) good += .4f * (ring - outside) / ring;
    }
    return good * step / kRays;
}

/// Looks for the middle and the radius around ([x0], [y0]) at which most rays go from
/// not red over red to not red. First roughly, and closely only what is worth it.
bool measure(const Plane &p, int x0, int y0, float scale, Place &out) {
    float best = 0, bx = 0, by = 0, br = 0;
    auto look = [&](float x, float y, float r, int step) {
        const float good = like(p, x, y, r, step);
        if (good > best) best = good, bx = x, by = y, br = r;
    };
    constexpr float cross[5][2] = {{0, 0}, {.7f, 0}, {-.7f, 0}, {0, .7f}, {0, -.7f}};
    for (float r = kSmall - .4f; r <= kLarge + 1; r *= 1.13f) {
        for (auto &o : cross) look(x0 + o[0], y0 + o[1], r, 4);
    }
    if (best < .36f) return false;
    const float mx = bx, my = by, mr = br;
    best = 0;
    for (float oy : {-.5f, 0.f, .5f}) {
        for (float ox : {-.5f, 0.f, .5f}) {
            for (float s : {.93f, 1.f, 1.07f}) look(mx + ox, my + oy, mr * s, 1);
        }
    }
    if (best < .45f) return false;
    out = {(bx + .5f) * scale, (by + .5f) * scale, br * scale, best};
    return true;
}

}  // namespace

Plane half(const Plane &p) {
    Plane out{{}, p.w / 2, p.h / 2};
    out.of.resize(size_t(out.w) * out.h);
    for (int y = 0; y < out.h; y++) {
        const uint8_t *a = p.of.data() + y * 2 * p.w, *b = a + p.w;
        uint8_t *to = out.of.data() + y * out.w;
        for (int x = 0; x < out.w; x++) to[x] = (a[2 * x] + a[2 * x + 1] + b[2 * x] + b[2 * x + 1]) >> 2;
    }
    return out;
}

Plane redness(const Frame &f, const Arch &arch) {
    const Area &a = arch.outer, &g = arch.gap;
    Plane out{{}, a.width() / 2, a.height() / 2};
    out.of.resize(size_t(out.w) * out.h);
    for (int y = 0; y < out.h; y++) {
        const int py = a.top / 2 + y;
        const uint8_t *u = f.u + py * f.uvStride, *v = f.v + py * f.uvStride, *l = f.y + py * 2 * f.yStride;
        uint8_t *to = out.of.data() + y * out.w;
        const bool gap = py * 2 >= g.top && py * 2 < g.bottom;
        for (int x = 0; x < out.w; x++) {
            const int px = a.left / 2 + x;
            if (gap && px * 2 >= g.left && px * 2 < g.right) {
                x = g.right / 2 - a.left / 2 - 1;
                continue;
            }
            const int red = v[px * f.uvStep] - 128;
            if (red < 3) continue;
            // Yellow and brown have far less blue, violet has more.
            const int r = red * 2 - std::abs(u[px * f.uvStep] - 128);
            if (r > 0) to[x] = forLight(r, l[px * 2]);
        }
    }
    return out;
}

std::vector<Place> findRings(const Plane &red, const Area &from) {
    std::vector<Place> found, kept;
    Plane layer = red;
    float scale = 2;
    for (int k = 0; k < kLayers; k++, scale *= 2) {
        if (std::min(layer.w, layer.h) < kLarge * 2) break;
        for (int i : centres(layer)) {
            Place p;
            if (measure(layer, i % layer.w, i / layer.w, scale, p)) found.push_back(p);
        }
        if (k + 1 < kLayers) layer = half(layer);
    }
    std::stable_sort(found.begin(), found.end(), [](auto &a, auto &b) { return a.score > b.score; });
    for (const Place &r : found) {
        if (kept.size() == kMostRings) break;
        const bool same = std::any_of(kept.begin(), kept.end(), [&](const Place &k) {
            return std::max(std::abs(k.x - r.x), std::abs(k.y - r.y)) < std::max(k.radius, r.radius) * .5f;
        });
        if (!same) kept.push_back(r);
    }
    for (Place &r : kept) r.x += from.left, r.y += from.top;
    return kept;
}

float facing(const Plane &red, const Area &from, const Place &ring, int rotation) {
    const float x = (ring.x - from.left) / 2 - .5f, y = (ring.y - from.top) / 2 - .5f, r = ring.radius / 2;
    // The farthest red from the middle, on a few lines beside each other.
    auto reach = [&](float dx, float dy) {
        float sum = 0;
        for (float side : {-.12f, 0.f, .12f}) {
            float last = 0;
            for (float m = .3f; m < 1.35f; m += .04f) {
                if (at(red, x + (dx * m + dy * side) * r, y + (dy * m + dx * side) * r) >= 14) last = m;
            }
            sum += last;
        }
        return sum / 3;
    };
    const float across = reach(1, 0) + reach(-1, 0), along = reach(0, 1) + reach(0, -1);
    const bool lies = rotation == 90 || rotation == 270;
    const float wide = lies ? along : across, high = lies ? across : along;
    return high > 0 ? wide / high : 1;
}

}  // namespace signs
