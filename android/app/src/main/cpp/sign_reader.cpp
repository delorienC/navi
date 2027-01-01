#include "sign_reader.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

#include "sign_types.h"

using namespace signs;

namespace {

/// The arch in the picture as the sensor gave it. [n]: side, up, down, gapSide, gapUp, and
/// how far the free middle is moved to the right and down.
Arch archOf(int width, int height, int rotation, const double *n) {
    if (!n) return {{0, 0, width / 8 * 8, height / 8 * 8}, {}, rotation};
    const bool lies = rotation == 90 || rotation == 270;
    const double w = lies ? height : width, h = lies ? width : height, whole = std::max(w, h);
    auto area = [&](double side, double up, double down, double right, double lower) {
        const double x = w / 2 + right * whole;
        double l = x - side * whole, r = x + side * whole, t = h / 2 + (lower - up) * whole, b = h / 2 + down * h;
        // Turned back to how the sensor lies.
        double sl = l, sr = r, st = t, sb = b;
        if (rotation == 90) sl = t, sr = b, st = w - r, sb = w - l;
        if (rotation == 180) sl = w - r, sr = w - l, st = h - b, sb = h - t;
        if (rotation == 270) sl = h - b, sr = h - t, st = l, sb = r;
        auto even = [](double v, int most) { return std::clamp(int(v) / 8 * 8, 0, most / 8 * 8); };
        return Area{even(sl, width), even(st, height), even(sr, width), even(sb, height)};
    };
    return {area(n[0], n[1], n[2], 0, 0), area(n[3], n[4], n[2], n[5], n[6]), rotation};
}

/// The end of the road in the picture as the sensor gave it, see archOf.
void roadEnd(int width, int height, int rotation, const double *n, float &x, float &y) {
    const bool lies = rotation == 90 || rotation == 270;
    const double w = lies ? height : width, h = lies ? width : height, whole = std::max(w, h);
    const double ux = w / 2 + n[5] * whole, uy = h / 2 + n[6] * whole;
    x = float(rotation == 90 ? uy : rotation == 180 ? w - ux : rotation == 270 ? h - uy : ux);
    y = float(rotation == 90 ? w - ux : rotation == 180 ? h - uy : rotation == 270 ? ux : uy);
}

/// Signs found in the arch from this size on (half the width) show where the next ones
/// stand, and at most so many: each strip takes time.
constexpr float kLeads = 14;
constexpr size_t kMostStrips = 2;
/// So many plates are read in one picture: each takes as long as the rest of it.
constexpr int kMostPlates = 2;

bool covers(const Place &a, const Place &b) {
    return std::max(std::abs(a.x - b.x), std::abs(a.y - b.y)) < std::max(a.radius, b.radius);
}

struct Shape {
    Place at;
    int sign;
    float sure, chance;
};

/// The other signs; of places that lie in each other only the surest is told.
std::vector<Shape> shapesIn(const Frame &f, const Arch &arch) {
    std::vector<Shape> all, kept;
    float patch[3 * kPatch * kPatch], x[kShapes];
    for (const Place &at : findShapes(f, arch)) {
        colourPatch(f, at, patch);
        readShape(patch, x);
        if (x[0] > .5f) continue;
        const int best = int(std::max_element(x + 1, x + kShapes) - x);
        all.push_back({at, best - 1, x[best], 1 - x[0]});
    }
    std::stable_sort(all.begin(), all.end(), [](auto &a, auto &b) { return a.sure > b.sure; });
    for (const Shape &l : all) {
        const bool near = std::any_of(kept.begin(), kept.end(), [&](const Shape &k) {
            return std::abs(k.at.x - l.at.x) < k.at.radius && std::abs(k.at.y - l.at.y) < k.at.radius;
        });
        if (!near) kept.push_back(l);
    }
    return kept;
}

}  // namespace

int32_t navi_signs(const uint8_t *y, const uint8_t *u, const uint8_t *v, int32_t yStride, int32_t uvStride,
                   int32_t uvStep, int32_t width, int32_t height, int32_t rotation, const double *arch, int32_t all,
                   float *out, int32_t most) {
    const Frame f{y, u, v, width, height, yStride, uvStride, uvStep, rotation};
    const Arch where = archOf(width, height, rotation, arch);
    int n = 0, plates = kMostPlates;
    auto tell = [&](const Place &p, int sign, float sure, float chance, float wide) {
        if (n == most) return;
        Plate below;
        const bool near = p.radius >= kPlateRadius && chance >= .5f && sure >= .4f && plates-- > 0;
        if (near) below = readPlate(f, p);
        const float look[kNaviLook] = {p.x, p.y, p.radius, float(sign), sure, chance, wide,
                                       near ? float(below.kind * 100000 + below.value) : -1.f, below.sure};
        std::copy(look, look + kNaviLook, out + kNaviLook * n++);
    };
    if (std::min(where.outer.width(), where.outer.height()) < 48) return 0;
    float patch[2 * kPatch * kPatch], x[kLimits];
    std::vector<Place> signs;  // those that are one, the surest first
    auto limits = [&](const Arch &in, const Behind *strip) {
        const Plane red = redness(f, in);
        for (const Place &ring : findRings(red, in.outer)) {
            const bool known = std::any_of(signs.begin(), signs.end(), [&](auto &s) { return covers(s, ring); });
            if (strip && (known || !strip->fits(ring))) continue;
            ringPatch(f, ring, patch);
            readLimit(patch, x);
            const int best = int(std::max_element(x + 1, x + kLimits) - x);
            const float chance = 1 - x[0];
            tell(ring, best, x[best], chance, chance < .5f ? 1 : facing(red, in.outer, ring, rotation));
            if (chance >= .5f && x[best] >= .6f) signs.push_back(ring);
        }
    };
    auto others = [&](const Arch &in, const Behind *strip) {
        for (const Shape &s : shapesIn(f, in)) {
            const bool known = std::any_of(signs.begin(), signs.end(), [&](auto &o) { return covers(o, s.at); });
            if (strip && (known || !strip->fits(s.at))) continue;
            tell(s.at, 100 + s.sign, s.sure, s.chance, 1);
            if (s.sure >= .6f) signs.push_back(s.at);
        }
    };
    limits(where, nullptr);
    const bool also = all && std::min(where.outer.width(), where.outer.height()) >= 96;
    if (also) others(where, nullptr);
    if (!arch) return n;
    // In the same picture on to the signs behind those found: the nearest lead.
    std::vector<Place> leads;
    for (const Place &s : signs) {
        if (s.radius >= kLeads) leads.push_back(s);
    }
    std::stable_sort(leads.begin(), leads.end(), [](auto &a, auto &b) { return a.radius > b.radius; });
    if (leads.size() > kMostStrips) leads.resize(kMostStrips);
    for (const Place &lead : leads) {
        Behind strip{lead, 0, 0};
        roadEnd(width, height, rotation, arch, strip.endX, strip.endY);
        const Arch in{strip.area(width, height), {}, rotation};
        if (std::min(in.outer.width(), in.outer.height()) < 48) continue;
        limits(in, &strip);
        if (also && std::min(in.outer.width(), in.outer.height()) >= 96) others(in, &strip);
    }
    return n;
}

void navi_sight(const uint8_t *y, const uint8_t *v, int32_t yStride, int32_t uvStride, int32_t uvStep, int32_t width,
                int32_t height, int32_t rotation, const double *arch, float *out) {
    const Area a = archOf(width, height, rotation, arch).outer;
    long long light = 0, count = 0, fine = 0, coarse = 0;
    // An edge that is sharp rises within a few pixels, a blurred one over many.
    for (int row = a.top; row < a.bottom; row += 8) {
        const uint8_t *r = y + row * yStride;
        for (int x = a.left; x + 16 < a.right; x += 4) {
            light += r[x];
            count++;
            const int rise = std::abs(r[x + 16] - r[x]);
            if (rise < 40) continue;
            int steepest = 0;
            for (int k = 0; k < 16; k += 2) steepest = std::max(steepest, std::abs(r[x + k + 2] - r[x + k]));
            fine += steepest;
            coarse += rise;
        }
    }
    out[0] = count ? float(light) / count : 0;
    out[1] = coarse > 40 * 50 ? std::min(1.f, float(fine) / coarse) : -1;
    // An edge counts little: grain is everywhere.
    long long grain = 0, pairs = 0;
    for (int row = a.top / 2; row < a.bottom / 2; row += 4) {
        const uint8_t *r = v + row * uvStride;
        for (int x = a.left / 2; x + 1 < a.right / 2; x += 4) {
            grain += std::min(12, std::abs(r[(x + 1) * uvStep] - r[x * uvStep]));
            pairs++;
        }
    }
    out[2] = pairs ? float(grain) / pairs : 0;
}
