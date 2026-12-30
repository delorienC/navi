import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/drawn_signs.dart';

/// Other things with red in them: none of them is a limit.
void _nothing(String what, Face face) {
  for (final d in [32.0, 48.0, 70.0, 110.0, 160.0]) {
    for (final blur in [0, 1]) {
      final frame = picture([Placed(face, 161.3, 120.7, d)], noise: 8, blur: blur);
      expect(readLimits(frame), isEmpty, reason: '$what at $d px, blur $blur');
    }
  }
}

void main() {
  setUpAll(loadPlates);

  test('weight, height, distance and other official signs, and 5 km/h', () {
    for (final name in plates.keys.where((n) => (int.tryParse(n) ?? 5) == 5)) {
      _nothing(name, plates[name]!);
    }
    expect(plates, hasLength(23));
  });

  test('no entry, stop, empty ring and rear lights', () {
    _nothing('no entry', (x, y) {
      if (x * x + y * y > 1) return null;
      return x.abs() < .65 && y.abs() < .17 ? white : red;
    });
    _nothing('stop', (x, y) {
      if (max(max(x.abs(), y.abs()), (x.abs() + y.abs()) / 1.414) > .97) return null;
      return y.abs() < .3 && x.abs() < .8 && (x * 5).floor().isEven ? white : red;
    });
    _nothing('empty ring', ringSign());
    _nothing('rear light', (x, y) => x * x + y * y > 1 ? null : (x * x + y * y < .1 ? white : red));
  });

  test('a ring with something that is no number', () {
    _nothing('bar', ringSign((x, y) => x.abs() < .5 && y.abs() < .12 ? black : null));
    _nothing('dot', ringSign((x, y) => x * x + y * y < .12 ? black : null));
    _nothing('two bars', ringSign((x, y) => (x.abs() - .25).abs() < .07 && y.abs() < .4 ? black : null));
  });

  test('pure noise and a red square', () {
    for (var seed = 1; seed <= 5; seed++) {
      final random = Random(seed);
      final colours = [red, white, black, sky];
      for (final size in [2, 6, 14]) {
        final cells = <int, Rgb>{};
        final frame = picture(
          const [],
          background: (x, y) => cells.putIfAbsent(y ~/ size * 1000 + x ~/ size, () => colours[random.nextInt(4)]),
          noise: 30,
        );
        expect(readLimits(frame), isEmpty, reason: 'seed $seed size $size');
      }
    }
    _nothing('red frame', (x, y) {
      final far = max(x.abs(), y.abs());
      return far > 1 ? null : (far > .76 ? red : white);
    });
  });

  test('broken planes of a tiny picture', () {
    final frame = picture(const [], width: 8, height: 8);
    expect(readLimits(frame), isEmpty);
    expect(frame, isA<CameraFrame>());
  });
}
