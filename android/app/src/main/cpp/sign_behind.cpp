// Where the next signs stand behind one that was found: signs on the same side of the road
// lie on the line from it to the end of the road, and the farther away the smaller.
#include "sign_types.h"

namespace signs {
namespace {
/// Nearer to the end of the road than this share of the way a sign is too small to read.
constexpr float kFarthest = .28f;
/// So far beside the line (half widths of a sign there) one may stand, higher or lower.
constexpr float kBeside = 2.6f;
/// How much larger or smaller it may be than the line tells: other signs, other posts.
constexpr float kSmaller = .6f, kLarger = 1.6f;
}  // namespace

Area Behind::area(int width, int height) const {
    const float ex = endX + (sign.x - endX) * kFarthest, ey = endY + (sign.y - endY) * kFarthest;
    const float room = sign.radius * (kBeside + 1);
    auto even = [](float v, int most) { return std::clamp(int(v) / 8 * 8, 0, most / 8 * 8); };
    return {even(std::min(sign.x, ex) - room, width), even(std::min(sign.y, ey) - room, height),
            even(std::max(sign.x, ex) + room + 8, width), even(std::max(sign.y, ey) + room + 8, height)};
}

bool Behind::fits(const Place &p) const {
    const float dx = sign.x - endX, dy = sign.y - endY, all = dx * dx + dy * dy;
    if (all < 1) return false;
    const float share = ((p.x - endX) * dx + (p.y - endY) * dy) / all;
    if (share < kFarthest || share > .97f) return false;
    const float off = std::abs((p.x - endX) * dy - (p.y - endY) * dx) / std::sqrt(all), size = sign.radius * share;
    return off <= size * kBeside && p.radius >= size * kSmaller && p.radius <= size * kLarger;
}

}  // namespace signs
