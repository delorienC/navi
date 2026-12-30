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

/// A car from behind, as on the sign that forbids overtaking.
bool _car(double x, double y) =>
    (x.abs() < .26 && y > -.08 && y < .2) ||
    (x.abs() < .17 && y > -.24 && y <= -.08) ||
    ((x.abs() - .18).abs() < .06 && y >= .2 && y < .3);

void main() {
  test('weight and height signs', () {
    for (final text in ['10t', '12t']) {
      _nothing(text, limitSign(text, tall: .7));
    }
    _nothing('3,5 t', limitSign('3,5t', tall: .62));
    _nothing('7,5 t', limitSign('7,5t', tall: .62));
    final number = writing('2,2m', tall: .56, wide: .46);
    _nothing(
      '2,2 m',
      ringSign((x, y) {
        final triangle = (y < -.46 && x.abs() < (-.46 - y) * -1 + .28) || (y > .46 && x.abs() < .28 - (y - .46));
        return triangle || number(x, y) ? black : null;
      }),
    );
  });

  test('no overtaking', () {
    _nothing('overtaking', ringSign((x, y) => _car(x + .32, y) ? red : (_car(x - .32, y) ? black : null)));
  });

  test('no entry, stop, empty ring and rear lights', () {
    _nothing('no entry', (x, y) {
      if (x * x + y * y > 1) return null;
      return x.abs() < .65 && y.abs() < .17 ? white : red;
    });
    final stop = writing('1001', tall: .6, stroke: .12, wide: .6);
    _nothing('stop', (x, y) {
      if (max(max(x.abs(), y.abs()), (x.abs() + y.abs()) / 1.414) > .97) return null;
      return stop(x, y) ? white : red;
    });
    _nothing('empty ring', ringSign());
    _nothing('rear light', (x, y) => x * x + y * y > 1 ? null : (x * x + y * y < .1 ? white : red));
  });

  test('a ring with something that is no number', () {
    _nothing('bar', ringSign((x, y) => x.abs() < .5 && y.abs() < .12 ? black : null));
    _nothing('dot', ringSign((x, y) => x * x + y * y < .12 ? black : null));
    _nothing('two bars', ringSign((x, y) => (x.abs() - .25).abs() < .07 && y.abs() < .4 ? black : null));
    _nothing('single digit', limitSign('8'));
    _nothing('no such limit', limitSign('35'));
    _nothing('red number', ringSign((x, y) => writing('30')(x, y) ? red : null));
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
    final number = writing('50');
    _nothing('red frame', (x, y) {
      final far = max(x.abs(), y.abs());
      if (far > 1) return null;
      return far > .76 ? red : (number(x, y) ? black : white);
    });
  });

  test('broken planes of a tiny picture', () {
    final frame = picture(const [], width: 8, height: 8);
    expect(readLimits(frame), isEmpty);
    expect(frame, isA<CameraFrame>());
  });
}
