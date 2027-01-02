#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>

#include "sign_types.h"

namespace signs {
namespace {

// Made by tool/train_sign_net.py and tool/train_shape_net.py.
const uint8_t kLimitWeights[] = {
#include "limit_weights.inc"
};
const uint8_t kShapeWeights[] = {
#include "shape_weights.inc"
};

/// How many bytes the weights of a net take.
constexpr size_t bytesOf(int planes, int hidden, int kinds) {
    return 12 * (8 + planes * 25) + 16 * (8 + 12 * 9) + 24 * (8 + 16 * 9) + hidden * (8 + 384) + kinds * (8 + hidden);
}
static_assert(sizeof kLimitWeights == bytesOf(2, 40, kLimits), "limit_weights.inc belongs to another net");
static_assert(sizeof kShapeWeights == bytesOf(3, 48, kShapes), "shape_weights.inc belongs to another net");

/// One layer: per output its bias and its weights.
struct Layer {
    int outs, ins;
    std::vector<float> weights, bias;
};

/// A small net: three folds, two full layers, as tool/train_sign_net.py lays them out.
class Net {
  public:
    /// [planes] of a patch go in, [hidden] values stand between the full layers.
    Net(const uint8_t *data, int planes, int hidden, int kinds) : planes_(planes) {
        const int sizes[5][2] = {{12, planes * 25}, {16, 12 * 9}, {24, 16 * 9}, {hidden, 384}, {kinds, hidden}};
        for (int k = 0; k < 5; k++) {
            Layer &l = layers_[k];
            l.outs = sizes[k][0], l.ins = sizes[k][1];
            for (int o = 0; o < l.outs; o++) {
                float head[2];  // scale and bias, little endian as every phone is
                std::memcpy(head, data, 8);
                data += 8;
                l.bias.push_back(head[1]);
                for (int i = 0; i < l.ins; i++) l.weights.push_back(int8_t(*data++) * head[0]);
            }
        }
    }

    void read(const float *patch, float *out) const {
        std::vector<float> x = fold(patch, planes_, kPatch, layers_[0], 5, 2);
        x = halve(fold(x.data(), 12, 16, layers_[1], 3, 1), 16, 16);
        x = halve(fold(x.data(), 16, 8, layers_[2], 3, 1), 24, 8);
        x = full(x, layers_[3]);
        for (float &v : x) v = std::max(0.f, v);
        x = full(x, layers_[4]);
        const float most = *std::max_element(x.begin(), x.end());
        float sum = 0;
        for (float &v : x) sum += v = std::exp(v - most);
        for (size_t i = 0; i < x.size(); i++) out[i] = x[i] / sum;
    }

  private:
    int planes_;
    std::array<Layer, 5> layers_;

    /// Slides the k x k weights over the planes; outside is 0, and so is everything below 0.
    static std::vector<float> fold(const float *x, int planes, int size, const Layer &l, int k, int step) {
        const int to = size / step, edge = k / 2, wide = size + 2 * edge, row = wide / step + 1;
        // With an edge of zeros, and every [step]-th value beside each other: whole rows
        // are then added at once.
        std::vector<float> in(size_t(planes) * wide * row * step);
        for (int p = 0; p < planes; p++) {
            for (int y = 0; y < size; y++) {
                float *r = in.data() + (size_t(p) * wide + y + edge) * row * step;
                for (int c = 0; c < size; c++) {
                    r[(c + edge) % step * row + (c + edge) / step] = x[(p * size + y) * size + c];
                }
            }
        }
        std::vector<float> out(size_t(l.outs) * to * to);
        for (int o = 0; o < l.outs; o++) {
            float *plane = out.data() + size_t(o) * to * to;
            std::fill(plane, plane + to * to, l.bias[o]);
            const float *w = l.weights.data() + size_t(o) * l.ins;
            for (int p = 0; p < planes; p++) {
                for (int j = 0; j < k; j++) {
                    for (int i = 0; i < k; i++) {
                        const float weight = *w++;
                        for (int y = 0; y < to; y++) {
                            const float *from =
                                in.data() + (size_t(p) * wide + y * step + j) * row * step + i % step * row + i / step;
                            float *sum = plane + y * to;
                            for (int c = 0; c < to; c++) sum[c] += from[c] * weight;
                        }
                    }
                }
            }
            for (int c = 0; c < to * to; c++) plane[c] = std::max(0.f, plane[c]);
        }
        return out;
    }

    /// The largest of each 2 x 2.
    static std::vector<float> halve(const std::vector<float> &x, int planes, int size) {
        const int to = size / 2;
        std::vector<float> out(size_t(planes) * to * to);
        for (int p = 0; p < planes; p++) {
            for (int y = 0; y < to; y++) {
                const float *a = x.data() + (p * size + y * 2) * size, *b = a + size;
                float *r = out.data() + (p * to + y) * to;
                for (int c = 0; c < to; c++) {
                    r[c] = std::max(std::max(a[2 * c], a[2 * c + 1]), std::max(b[2 * c], b[2 * c + 1]));
                }
            }
        }
        return out;
    }

    static std::vector<float> full(const std::vector<float> &x, const Layer &l) {
        std::vector<float> out(l.outs);
        for (int o = 0; o < l.outs; o++) {
            const float *w = l.weights.data() + size_t(o) * l.ins;
            float sum = l.bias[o];
            for (int i = 0; i < l.ins; i++) sum += x[i] * w[i];
            out[o] = sum;
        }
        return out;
    }
};

}  // namespace

void readLimit(const float *patch, float *out) {
    static const Net net(kLimitWeights, 2, 40, kLimits);
    net.read(patch, out);
}

void readShape(const float *patch, float *out) {
    static const Net net(kShapeWeights, 3, 48, kShapes);
    net.read(patch, out);
}

}  // namespace signs
