import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'sign_net_weights.dart';
import 'sign_patch.dart';

/// Outputs of the net: 0 is "no limit", all others are km/h / 10.
const _kinds = 14;

/// One layer: per output its bias and its weights.
class _Layer {
  final int outs, ins;
  final Float32List weights, bias;
  _Layer(this.outs, this.ins) : weights = Float32List(outs * ins), bias = Float32List(outs);
}

/// The layers as tool/train_sign_net.py lays them out: three folds, two full ones.
final List<_Layer> _net = () {
  final data = base64Decode(signNetWeights).buffer.asByteData();
  var at = 0;
  return [
    for (final (outs, ins) in const [(12, 2 * 25), (16, 12 * 9), (24, 16 * 9), (40, 384), (_kinds, 40)])
      () {
        final layer = _Layer(outs, ins);
        for (var o = 0; o < outs; o++) {
          final scale = data.getFloat32(at, Endian.little);
          layer.bias[o] = data.getFloat32(at + 4, Endian.little);
          at += 8;
          for (var i = 0; i < ins; i++) {
            layer.weights[o * ins + i] = data.getInt8(at++) * scale;
          }
        }
        return layer;
      }(),
  ];
}();

/// The likeliest limit on the sign in [patch], how sure that is, and how likely it
/// is any limit at all (0 to 1).
({int kmh, double sure, double chance}) readPatch(Uint8List patch) {
  final [one, two, three, four, five] = _net;
  var x = Float32List(patch.length);
  for (var i = 0; i < x.length; i++) {
    x[i] = patch[i] / 255;
  }
  x = _fold(x, 2, patchSize, one, 5, 2);
  x = _halve(_fold(x, 12, 16, two, 3, 1), 16, 16);
  x = _halve(_fold(x, 16, 8, three, 3, 1), 24, 8);
  x = _full(x, four);
  for (var i = 0; i < x.length; i++) {
    x[i] = max(0, x[i]);
  }
  x = _full(x, five);
  final most = x.reduce(max);
  final sum = x.fold(0.0, (s, v) => s + exp(v - most));
  var best = 1;
  for (var k = 2; k < _kinds; k++) {
    if (x[k] > x[best]) best = k;
  }
  return (kmh: best * 10, sure: exp(x[best] - most) / sum, chance: 1 - exp(x[0] - most) / sum);
}

/// Slides the [k] x [k] weights of [l] over the [size] x [size] planes of [x];
/// outside is 0, and so is everything below 0.
Float32List _fold(Float32List x, int planes, int size, _Layer l, int k, int step) {
  final to = size ~/ step, half = k ~/ 2;
  final out = Float32List(l.outs * to * to);
  for (var o = 0; o < l.outs; o++) {
    for (var y = 0; y < to; y++) {
      final cy = y * step;
      for (var c = 0; c < to; c++) {
        final cx = c * step;
        var sum = l.bias[o];
        for (var p = 0; p < planes; p++) {
          for (var j = max(0, half - cy); j < k && cy + j - half < size; j++) {
            final row = (p * size + cy + j - half) * size + cx - half;
            final w = ((o * planes + p) * k + j) * k;
            for (var i = max(0, half - cx); i < k && cx + i - half < size; i++) {
              sum += x[row + i] * l.weights[w + i];
            }
          }
        }
        if (sum > 0) out[(o * to + y) * to + c] = sum;
      }
    }
  }
  return out;
}

/// The largest of each 2 x 2.
Float32List _halve(Float32List x, int planes, int size) {
  final to = size ~/ 2, out = Float32List(planes * to * to);
  for (var p = 0; p < planes; p++) {
    for (var y = 0; y < to; y++) {
      for (var c = 0; c < to; c++) {
        final a = (p * size + y * 2) * size + c * 2;
        out[(p * to + y) * to + c] = max(max(x[a], x[a + 1]), max(x[a + size], x[a + size + 1]));
      }
    }
  }
  return out;
}

Float32List _full(Float32List x, _Layer l) {
  final out = Float32List(l.outs);
  for (var o = 0; o < l.outs; o++) {
    var sum = l.bias[o];
    for (var i = 0; i < l.ins; i++) {
      sum += x[i] * l.weights[o * l.ins + i];
    }
    out[o] = sum;
  }
  return out;
}
