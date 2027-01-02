#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

#include "sign_types.h"

namespace signs {
namespace {

// Made by tool/train_plate_net.py; the letters are those of tool/draw_plates.py: "^" is an
// arrow up, "N" the words "bei Nässe", "T" a lorry, "<" and ">" an arrow to the side, "?"
// anything else. The weights of today never answer "<" or ">": the net that had learned them
// read other plates worse.
const uint8_t kPlateWeights[] = {
#include "plate_weights.inc"
};
constexpr char kLetters[] = "0123456789,-kmh^NT?<>";
constexpr int kKinds = sizeof kLetters;  // the letters and "nothing here"

/// The part of the picture, in radii of the sign: from its middle to each side and down.
constexpr float kSide = 1.5f, kFrom = .85f;
/// So sure an arrow to the side must be where the looks at it do not agree.
constexpr float kArrow = .65f;
/// How much lower a second plate hangs, below a low one and below a high one.
constexpr float kSecond[] = {.65f, .95f};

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

    /// A window over some rows of a plane, [rowW] apart, added to one row [n] long: all its
    /// weights at once, as each way to the memory takes longer than the sum.
    template <int kHigh, int kWide, int kStep = 1>
    static void window(const float *__restrict from, int rowW, const float *__restrict by, float *__restrict to, int n) {
        for (int c = 0; c < n; c++) {
            float sum = 0;
            for (int j = 0; j < kHigh; j++) {
                for (int i = 0; i < kWide; i++) sum += from[j * rowW + c * kStep + i] * by[j * kWide + i];
            }
            to[c] += sum;
        }
    }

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
                const float *from = in.data() + size_t(p) * rows * rowW;
                for (int y = 0; y < toH; y++) {
                    float *to = plane + y * toW;
                    const float *at = from + size_t(y) * f.step * rowW;
                    if (f.high == 3) {
                        window<3, 3>(at, rowW, weight, to, toW);
                    } else if (f.high == 5) {
                        window<5, 5, 2>(at, rowW, weight, to, toW);
                    } else if (f.high == 4) {
                        window<4, 5>(at, rowW, weight, to, toW);
                    } else {
                        window<1, 1>(at, rowW, weight, to, toW);
                    }
                }
                weight += f.high * f.wide;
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

/// How likely each letter is in each column of the patch.
struct Seen {
    std::vector<float> of;
    int columns;
    float at(int column, int letter) const { return of[column * kKinds + letter]; }
};

Seen seenIn(const std::vector<float> &x, int columns) {
    Seen s{std::vector<float>(x.size()), columns};
    for (int c = 0; c < columns; c++) {
        float most = x[c], sum = 0;
        for (int k = 1; k < kKinds; k++) most = std::max(most, x[k * columns + c]);
        for (int k = 0; k < kKinds; k++) sum += s.of[c * kKinds + k] = std::exp(x[k * columns + c] - most);
        for (int k = 0; k < kKinds; k++) s.of[c * kKinds + k] /= sum;
    }
    return s;
}

/// The likeliest letter of each column, and how sure the least sure of them is.
std::string lettersOf(const Seen &seen, float &sure) {
    std::string text;
    sure = 1;
    int before = 0;
    for (int c = 0; c < seen.columns; c++) {
        const float *of = seen.of.data() + c * kKinds;
        const int best = int(std::max_element(of, of + kKinds) - of);
        if (best && best != before) {
            text += kLetters[best - 1];
            sure = std::min(sure, of[best]);
        }
        before = best;
    }
    return text;
}

/// Something that plates really say.
struct Saying {
    std::vector<uint8_t> letters;  // as the net numbers them
    Plate plate;
    /// How common it is: where a letter is blurred the likely one is meant.
    float common;
};

std::vector<uint8_t> numbered(const std::string &text) {
    std::vector<uint8_t> out;
    for (char c : text) out.push_back(uint8_t(std::strchr(kLetters, c) - kLetters + 1));
    return out;
}

/// All distances and hours that stand on plates.
std::vector<Saying> sayings() {
    std::vector<Saying> all;
    auto far = [&](const std::string &text, int metres, float common) {
        const auto letters = numbered(text);
        all.push_back({letters, {2, metres}, common});
        // With arrows up; one of them may be hidden.
        all.push_back({numbered("^" + text + "^"), {1, metres}, common});
        all.push_back({numbered("^" + text), {1, metres}, common * .3f});
        all.push_back({numbered(text + "^"), {1, metres}, common * .3f});
    };
    for (int m = 50; m < 1000; m += 10) {
        const bool often = m % 100 == 0 || m == 50 || m == 150 || m == 250;
        far(std::to_string(m) + "m", m, often ? 1 : m % 50 == 0 || m == 80 ? .5f : .1f);
    }
    for (int km = 1; km <= 30; km += km < 15 ? 1 : 5) {
        far(std::to_string(km) + "km", km * 1000, km <= 10 ? 1 : .4f);
        for (int part = 1; part < 10 && km < 10; part++) {
            far(std::to_string(km) + "," + std::to_string(part) + "km", km * 1000 + part * 100, .3f);
        }
    }
    const std::pair<int, int> often[] = {{22, 6}, {6, 22}, {6, 20}, {6, 19}, {6, 18}, {7, 17}, {7, 18}, {7, 16},
                                         {8, 17}, {8, 18}, {20, 6}, {7, 19}, {8, 16}, {22, 5}, {6, 17}};
    for (int from = 0; from < 25; from++) {
        for (int to = 0; to < 25; to++) {
            if (from % 24 == to % 24) continue;
            const bool known = std::find(std::begin(often), std::end(often), std::pair(from, to)) != std::end(often);
            all.push_back({numbered(std::to_string(from) + "-" + std::to_string(to) + "h"), {3, from * 100 + to}, known ? 1 : .1f});
        }
    }
    return all;
}

/// How likely [letters] is what stands there, over all ways to spread them over the columns.
double likely(const Seen &seen, const std::vector<uint8_t> &letters) {
    constexpr int kMost = 12;
    const int n = int(letters.size());
    if (n == 0 || n > kMost) return 0;
    // After k letters: [gap] behind the last one, [on] still at it.
    double gap[kMost + 1] = {seen.at(0, 0)}, on[kMost + 1] = {};
    on[1] = seen.at(0, letters[0]);
    for (int c = 1; c < seen.columns; c++) {
        for (int k = std::min(n, c + 1); k >= 1; k--) {
            const int letter = letters[k - 1];
            const bool twice = k > 1 && letters[k - 2] == letter;
            gap[k] = (gap[k] + on[k]) * seen.at(c, 0);
            on[k] = (on[k] + gap[k - 1] + (twice ? 0 : on[k - 1])) * seen.at(c, letter);
        }
        gap[0] *= seen.at(c, 0);
    }
    return gap[n] + on[n];
}

/// What the plate says. Where the letters make no sense, e.g. "6-2h", the saying that fits
/// them best is meant if it is much likelier than the others.
Plate meaning(const Seen &seen) {
    float sure;
    const std::string text = lettersOf(seen, sure);
    if (text.empty()) return {0, 0, sure};
    const std::string alone = "NT<>";
    constexpr int kAlone[] = {4, 5, 7, 8};
    if (text.size() == 1 && alone.find(text) != std::string::npos) return {kAlone[alone.find(text)], 0, sure};
    const Plate other{6, 0, sure};
    if (text.find_first_of("NT?<>") != std::string::npos) return other;
    static const std::vector<Saying> known = sayings();
    const Saying *best = nullptr;
    double most = 0, all = 0, same = 0, fits = 0;
    for (const Saying &s : known) {
        const double p = likely(seen, s.letters), q = p * s.common;
        all += q;
        if (q > most) most = q, best = &s, fits = p;
    }
    if (!best) return other;
    // With one arrow or two: it says the same.
    for (const Saying &s : known) {
        if (s.plate.kind == best->plate.kind && s.plate.value == best->plate.value) same += likely(seen, s.letters) * s.common;
    }
    const double lean = same / all, near = std::min(1., fits / std::max(1e-60, likely(seen, numbered(text))));
    if (lean < .5 || near < .1) return other;
    return {best->plate.kind, best->plate.value, float(lean * std::sqrt(near))};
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

namespace {

/// [sign] a little beside where it was found: [side] and [down] in half widths of it, as
/// the picture is upright.
Place beside(const Place &sign, int rotation, float side, float down, float zoom) {
    const float x = side * sign.radius, y = down * sign.radius;
    Place at = sign;
    at.radius *= zoom;
    if (rotation == 90) return at.x += y, at.y -= x, at;
    if (rotation == 180) return at.x -= x, at.y -= y, at;
    if (rotation == 270) return at.x -= y, at.y += x, at;
    return at.x += x, at.y += y, at;
}

/// The sign is never found to the pixel: the plate is read at places a little beside each
/// other, and what most of them say counts.
Plate readAt(const Frame &f, const Place &sign) {
    static const PlateNet net;
    constexpr float kLooks[][3] = {{0, 0, 1}, {-.04f, .03f, .94f}, {.04f, -.03f, 1.06f}};
    constexpr int kTimes = sizeof kLooks / sizeof *kLooks;
    Plate read[kTimes];
    for (int k = 0; k < kTimes; k++) {
        float patch[kPlateWide * kPlateTall];
        platePatch(f, beside(sign, f.rotation, kLooks[k][0], kLooks[k][1], kLooks[k][2]), patch);
        int columns;
        const std::vector<float> x = net.read(patch, columns);
        read[k] = meaning(seenIn(x, columns));
        // Clearly nothing there, as below most signs: that is enough.
        if (k == 0 && read[0].kind == 0 && read[0].sure > .99f) return read[0];
        // So are two that agree.
        if (k == 1 && read[0].kind == read[1].kind && read[0].value == read[1].value) {
            read[0].sure = (read[0].sure + read[1].sure) / 2;
            return read[0];
        }
    }
    Plate best;
    float most = -1;
    for (const Plate &a : read) {
        float sum = 0;
        for (const Plate &b : read) sum += a.kind == b.kind && a.value == b.value ? b.sure : 0;
        if (sum > most) most = sum, best = a;
    }
    best.sure = most / kTimes;
    // Many pictures on plates look a little like an arrow to the side.
    if ((best.kind == 7 || best.kind == 8) && best.sure < kArrow) best.kind = 6;
    return best;
}

}  // namespace

Plate readPlate(const Frame &f, const Place &sign) {
    const Plate first = readAt(f, sign);
    if (first.kind != 6) return first;
    // Words, e.g. "Lärmschutz": the plate below them may say from when to when.
    for (const float down : kSecond) {
        const Plate second = readAt(f, beside(sign, f.rotation, 0, down, 1));
        if (second.kind != 0 && second.kind != 6) return second;
    }
    return first;
}

}  // namespace signs
