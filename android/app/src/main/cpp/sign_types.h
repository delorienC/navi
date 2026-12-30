// The reader of road signs: finds places that may be a sign and tells what they show.
// Nothing is kept from one picture to the next.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

namespace signs {

/// One picture as YUV 4:2:0 planes, as the sensor gave it.
struct Frame {
    const uint8_t *y, *u, *v;
    int width, height;
    int yStride, uvStride;
    /// Bytes from one u (or v) value to the next in a row.
    int uvStep;
    /// Degrees to turn the picture clockwise until it is upright: 0, 90, 180 or 270.
    int rotation;
};

/// A part of the picture in pixels of the y plane; all numbers are multiples of 8.
struct Area {
    int left = 0, top = 0, right = 0, bottom = 0;
    int width() const { return right - left; }
    int height() const { return bottom - top; }
};

/// Where to look: in [outer], but not in [gap], the free middle. That is round at the
/// top of the upright picture; [rotation] as in [Frame].
struct Arch {
    Area outer, gap;
    int rotation = 0;

    /// What of the row [y] is free, in pixels: from [left] up to [right].
    struct Span {
        int left, right;
    };
    Span free(int y) const {
        if (y < gap.top || y >= gap.bottom) return {0, 0};
        const bool lies = rotation == 90 || rotation == 270;
        const float round = (lies ? gap.height() : gap.width()) / 2.f;
        // How far the row is from where the free middle is widest, or for a picture that
        // lies on its side from the line through the middle.
        const float off = lies              ? std::abs(y + .5f - (gap.top + gap.bottom) / 2.f)
                          : rotation == 180 ? y + .5f - (gap.bottom - round)
                                            : gap.top + round - y - .5f;
        const int cut = off <= 0 ? 0 : int(round - std::sqrt(std::max(0.f, round * round - off * off)));
        if (lies) return {gap.left + (rotation == 90 ? cut : 0), gap.right - (rotation == 270 ? cut : 0)};
        return {gap.left + cut, gap.right - cut};
    }
};

/// A place that may be a sign, in pixels of the y plane.
struct Place {
    float x, y;
    /// Half the width of the outer edge.
    float radius;
    /// How much it looks like a sign, 0 to 1.
    float score;
};

/// One value for a square of pixels, of a part of the picture.
struct Plane {
    std::vector<uint8_t> of;
    int w = 0, h = 0;
};

/// The nearest whole number, for places in a picture; far faster than std::lround.
inline int nearest(float v) { return int(v + 1000.5f) - 1000; }

/// How strong a colour is for the brightness of its place, 0 to 255: a sign in the shade
/// is as coloured as one in the sun.
class ForLight {
  public:
    ForLight() {
        for (int l = 0; l < 256; l++) share_[l] = (160 << 12) / (l + 12);
    }
    uint8_t operator()(int colour, int light) const {
        const int v = colour * share_[light] >> 12;
        return uint8_t(v < 0 ? 0 : v > 255 ? 255 : v);
    }

  private:
    int share_[256];
};
inline const ForLight forLight;

Plane half(const Plane &p);

/// The clearest red rings.
std::vector<Place> findRings(const Plane &red, const Area &from);
/// How red each square of 2 x 2 pixels in the arch is.
Plane redness(const Frame &f, const Arch &arch);
/// How wide the ring is for its height, both upright; 1 for a sign that faces the car.
float facing(const Plane &red, const Area &from, const Place &ring, int rotation);

/// Places that may be another sign than a limit.
std::vector<Place> findShapes(const Frame &f, const Arch &arch);

constexpr int kPatch = 32;
/// The inside of a ring: brightness and red, 2 planes. 0 to 1.
void ringPatch(const Frame &f, const Place &at, float *out);
/// The same with all colours: brightness, blue and red, 3 planes.
void colourPatch(const Frame &f, const Place &at, float *out);

constexpr int kLimits = 14, kShapes = 26;
/// How likely each answer is; 0 is "no sign".
void readLimit(const float *patch, float *out);
void readShape(const float *patch, float *out);

}  // namespace signs
