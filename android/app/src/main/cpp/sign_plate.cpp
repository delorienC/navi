#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>

#include "sign_types.h"

namespace signs {
namespace {

// Made by tool/train_plate_net.py; the letters are those of tool/draw_plates.py: "^" is an
// arrow up, "N" the words "bei Nässe", "T" a lorry, "?" anything else.
const uint8_t kPlateWeights[] = {
#include "plate_weights.inc"
};
constexpr char kLetters[] = "0123456789,-kmh^NT?";
constexpr int kKinds = sizeof kLetters;  // the letters and "nothing here"

/// The part of the picture, in radii of the sign: from its middle to each side and down.
constexpr float kSide = 1.5f, kFrom = .85f;

/// One fold of the net: how many planes go in and out, how large its window is, how far it
/// goes from place to place, and whether only the larger of two rows is kept after it.
struct Fold {
    int ins, outs, high, wide, step;
    bool halve;
};
constexpr Fold kFolds[] = {{1, 20, 5, 5, 2, false}, {20, 32, 3, 3, 1, true},  {32, 48, 3, 3, 1, true},
                           {48, 64, 3, 3, 1, true}, {64, 96, 4, 5, 1, false}, {96, kKinds, 1, 1, 1, false}};
constexpr int kCount = sizeof kFolds / sizeof *kFolds;

constexpr size_t bytesOf() {
    size_t sum = 0;
    for (const Fold &f : kFolds) sum += f.outs * (8 + f.ins * f.high * f.wide);
    return sum;
}
static_assert(sizeof kPlateWeights == bytesOf(), "plate_weights.inc belongs to another net");

class PlateNet {
  public:
    PlateNet() {
        const uint8_t *data = kPlateWeights;
        for (int k = 0; k < kCount; k++) {
            const Fold &f = kFolds[k];
            for (int o = 0; o < f.outs; o++) {
                float head[2];  // scale and bias, little endian as every phone is
                std::memcpy(head, data, 8);
                data += 8;
                bias_[k].push_back(head[1]);
                for (int i = 0; i < f.ins * f.high * f.wide; i++) weights_[k].push_back(int8_t(*data++) * head[0]);
            }
        }
    }

    /// The scores of each letter, for each of the columns of the patch.
    std::vector<float> read(const float *patch, int &columns) const {
        std::vector<float> x(patch, patch + kPlateWide * kPlateTall);
        int h = kPlateTall, w = kPlateWide;
        for (int k = 0; k < kCount; k++) x = fold(x, h, w, k);
        columns = w;
        return x;
    }

  private:
    std::array<std::vector<float>, kCount> weights_, bias_;

    std::vector<float> fold(const std::vector<float> &x, int &h, int &w, int k) const {
        const Fold &f = kFolds[k];
        // The last window but one is as high as what is left: one row stays.
        const bool whole = f.high == h;
        const int up = whole ? 0 : f.high / 2, side = f.wide / 2, toH = whole ? 1 : h / f.step, toW = w / f.step;
        const int rowW = w + 2 * side, rows = h + 2 * up;
        std::vector<float> in(size_t(f.ins) * rows * rowW), out(size_t(f.outs) * toH * toW);
        for (int p = 0; p < f.ins; p++) {
            for (int y = 0; y < h; y++) {
                std::copy_n(x.data() + (size_t(p) * h + y) * w, w, in.data() + (size_t(p) * rows + y + up) * rowW + side);
            }
        }
        for (int o = 0; o < f.outs; o++) {
            float *plane = out.data() + size_t(o) * toH * toW;
            std::fill_n(plane, toH * toW, bias_[k][o]);
            const float *weight = weights_[k].data() + size_t(o) * f.ins * f.high * f.wide;
            for (int p = 0; p < f.ins; p++) {
                for (int j = 0; j < f.high; j++) {
                    for (int i = 0; i < f.wide; i++) {
                        const float v = *weight++;
                        for (int y = 0; y < toH; y++) {
                            const float *from = in.data() + (size_t(p) * rows + y * f.step + j) * rowW + i;
                            float *to = plane + y * toW;
                            if (f.step == 1) {
                                for (int c = 0; c < toW; c++) to[c] += from[c] * v;
                            } else {
                                for (int c = 0; c < toW; c++) to[c] += from[c * f.step] * v;
                            }
                        }
                    }
                }
            }
        }
        h = toH, w = toW;
        if (k + 1 < kCount) {
            for (float &v : out) v = std::max(0.f, v);
        }
        if (!f.halve) return out;
        std::vector<float> less(out.size() / 2);
        for (int p = 0; p < f.outs; p++) {
            for (int y = 0; y < h / 2; y++) {
                const float *a = out.data() + (size_t(p) * h + 2 * y) * w, *b = a + w;
                float *to = less.data() + (size_t(p) * (h / 2) + y) * w;
                for (int c = 0; c < w; c++) to[c] = std::max(a[c], b[c]);
            }
        }
        h /= 2;
        return less;
    }
};

/// The letters of the plate, and how sure the least sure of them is.
std::string lettersOf(const std::vector<float> &x, int columns, float &sure) {
    std::string text;
    sure = 1;
    int before = 0;
    for (int c = 0; c < columns; c++) {
        int best = 0;
        for (int k = 1; k < kKinds; k++) {
            if (x[k * columns + c] > x[best * columns + c]) best = k;
        }
        float sum = 0;
        for (int k = 0; k < kKinds; k++) sum += std::exp(x[k * columns + c] - x[best * columns + c]);
        if (best && best != before) {
            text += kLetters[best - 1];
            sure = std::min(sure, 1 / sum);
        }
        before = best;
    }
    return text;
}

/// A whole number at [at] of [text], which moves behind it; -1 for none.
int number(const std::string &text, size_t &at) {
    const size_t from = at;
    int v = 0;
    while (at < text.size() && text[at] >= '0' && text[at] <= '9' && at - from < 4) v = v * 10 + text[at++] - '0';
    return at == from ? -1 : v;
}

Plate meaning(std::string text) {
    if (text.empty()) return {};
    if (text == "N") return {4};
    if (text == "T") return {5};
    const Plate other{6};
    const bool arrow = text.front() == '^' || text.back() == '^';
    if (text.front() == '^') text.erase(0, 1);
    if (!text.empty() && text.back() == '^') text.pop_back();
    size_t at = 0;
    const int first = number(text, at);
    if (first < 0) return other;
    std::string rest = text.substr(at);
    if (rest == "m" || rest == "km") {
        const int metres = first * (rest == "m" ? 1 : 1000);
        return metres >= 50 && metres <= 30000 && metres % 10 == 0 ? Plate{arrow ? 1 : 2, metres} : other;
    }
    if (rest.size() == 4 && rest[0] == ',' && rest[1] >= '0' && rest[1] <= '9' && rest.substr(2) == "km" && first < 30) {
        const int metres = first * 1000 + (rest[1] - '0') * 100;
        return metres ? Plate{arrow ? 1 : 2, metres} : other;
    }
    if (!arrow && !rest.empty() && rest[0] == '-') {
        at++;
        const int last = number(text, at);
        if (text.substr(at) == "h" && first <= 24 && last >= 0 && last <= 24 && first % 24 != last % 24) {
            return {3, first * 100 + last};
        }
    }
    return other;
}

}  // namespace

void platePatch(const Frame &f, const Place &sign, float *out) {
    const float cell = sign.radius * 2 * kSide / kPlateWide;
    const int n = std::clamp(nearest(cell), 1, 4);
    std::vector<float> all(kPlateWide * kPlateTall);
    for (int j = 0; j < kPlateTall; j++) {
        for (int i = 0; i < kPlateWide; i++) {
            float sum = 0;
            for (int b = 0; b < n; b++) {
                for (int a = 0; a < n; a++) {
                    const float ux = (i + (a + .5f) / n - kPlateWide / 2) * cell;
                    const float uy = kFrom * sign.radius + (j + (b + .5f) / n) * cell;
                    float dx = ux, dy = uy;
                    if (f.rotation == 90) dx = uy, dy = -ux;
                    if (f.rotation == 180) dx = -ux, dy = -uy;
                    if (f.rotation == 270) dx = -uy, dy = ux;
                    sum += smooth(f.y, f.yStride, 1, f.width, f.height, sign.x + dx - .5f, sign.y + dy - .5f);
                }
            }
            all[j * kPlateWide + i] = sum / (n * n);
        }
    }
    std::vector<float> sorted = all;
    std::sort(sorted.begin(), sorted.end());
    const float low = sorted[sorted.size() / 25], high = sorted[sorted.size() - 1 - sorted.size() / 25];
    for (size_t i = 0; i < all.size(); i++) {
        out[i] = std::clamp(std::round(40 + (all[i] - low) / std::max(12.f, high - low) * 175), 0.f, 255.f) / 255;
    }
}

Plate readPlate(const Frame &f, const Place &sign) {
    static const PlateNet net;
    // The sign is never found to the pixel: the plate is read at places a little beside
    // each other, and what most of them say counts.
    constexpr float kLooks[][3] = {{0, 0, 1}, {-.04f, .03f, .94f}, {.04f, -.03f, 1.06f}};
    constexpr int kTimes = sizeof kLooks / sizeof *kLooks;
    Plate read[kTimes];
    for (int k = 0; k < kTimes; k++) {
        const auto [side, down, zoom] = kLooks[k];
        // Down in the upright picture, as in platePatch.
        float dx = side * sign.radius, dy = down * sign.radius;
        if (f.rotation == 90) dx = down * sign.radius, dy = -side * sign.radius;
        if (f.rotation == 180) dx = -dx, dy = -dy;
        if (f.rotation == 270) dx = -down * sign.radius, dy = side * sign.radius;
        Place at = sign;
        at.x += dx, at.y += dy, at.radius *= zoom;
        float patch[kPlateWide * kPlateTall], sure;
        platePatch(f, at, patch);
        int columns;
        const std::vector<float> x = net.read(patch, columns);
        read[k] = meaning(lettersOf(x, columns, sure));
        read[k].sure = sure;
        // Clearly nothing there, as below most signs: that is enough.
        if (k == 0 && read[0].kind == 0 && sure > .99f) return read[0];
    }
    Plate best;
    float most = -1;
    for (const Plate &a : read) {
        float sum = 0;
        for (const Plate &b : read) sum += a.kind == b.kind && a.value == b.value ? b.sure : 0;
        if (sum > most) most = sum, best = a;
    }
    best.sure = most / kTimes;
    return best;
}

}  // namespace signs
