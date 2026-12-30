import 'dart:math';
import 'dart:typed_data';

import 'digit_templates.dart';
import 'disc_ink.dart';

/// Likeness below this, or two digits this close together: not read.
const _enough = 0.6, _margin = 0.07;

final List<List<Float64List>> _templates = [
  for (final variants in digitTemplates)
    [
      for (final hex in variants)
        _norm(Float64List.fromList([for (final c in hex.split('')) int.parse(c, radix: 16) / 15])),
    ],
];

/// Mean zero and length one, so that the product of two is their correlation.
Float64List _norm(Float64List v) {
  final mean = v.reduce((a, b) => a + b) / v.length;
  var square = 0.0;
  for (var i = 0; i < v.length; i++) {
    v[i] -= mean;
    square += v[i] * v[i];
  }
  final length = sqrt(square);
  if (length > 0) {
    for (var i = 0; i < v.length; i++) {
      v[i] /= length;
    }
  }
  return v;
}

/// Closed areas each digit can have.
bool _holesFit(int digit, int holes) => switch (digit) {
  0 || 6 || 9 => holes == 1,
  4 => holes <= 1,
  8 => holes == 2,
  _ => holes == 0,
};

({int digit, double score})? _readDigit(Glyph glyph) {
  final ink = _norm(Float64List.fromList(glyph.ink));
  var best = -1.0, second = -1.0, digit = 0;
  for (var d = 0; d < 10; d++) {
    var mine = -1.0;
    for (final t in _templates[d]) {
      var sum = 0.0;
      for (var i = 0; i < ink.length; i++) {
        sum += ink[i] * t[i];
      }
      mine = max(mine, sum);
    }
    if (mine > best) {
      second = best;
      best = mine;
      digit = d;
    } else {
      second = max(second, mine);
    }
  }
  if (best < _enough || best - second < _margin || !_holesFit(digit, glyph.holes)) return null;
  // Only the one is narrow.
  if (digit != 1 && glyph.shape < 0.34) return null;
  if (digit == 1 && glyph.shape > 0.62) return null;
  return (digit: digit, score: best);
}

/// The number the glyphs spell; the score is that of the weakest digit. Null if
/// one of them is not clearly a digit.
({int value, double score})? readNumber(List<Glyph> glyphs) {
  var value = 0, score = 1.0;
  for (final glyph in glyphs) {
    final read = _readDigit(glyph);
    if (read == null || (value == 0 && read.digit == 0)) return null;
    value = value * 10 + read.digit;
    score = min(score, read.score);
  }
  return (value: value, score: score);
}
