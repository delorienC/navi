import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/sign_reader/sign_shape_net.dart';

import 'support/drawn_signs.dart';

const Rgb _yellow = (240, 190, 20);

Face _diamond(Rgb inside) => (x, y) {
  final far = x.abs() + y.abs();
  return far > 1 ? null : (far > .72 ? white : inside);
};

/// A triangle with a red edge, standing on its tip or on its base.
Face _triangle({required bool tipDown, Face? inside}) => (x, y) {
  final v = tipDown ? -y : y; // 1 is the base
  final edge = min(.75 - v, (v + 1 - x.abs() * 1.9) * .47);
  if (edge < 0) return null;
  return edge < .17 ? red : (inside?.call(x, y) ?? white);
};

final _drawn = <SeenSign, Face>{
  SeenSign.priorityRoad: _diamond(_yellow),
  SeenSign.giveWay: _triangle(tipDown: true),
  SeenSign.noEntry: (x, y) => x * x + y * y > 1 ? null : (x.abs() < .75 && y.abs() < .2 ? white : red),
};

void main() {
  setUpAll(loadPlates);

  test('reads plain signs in several sizes and says where they are', () {
    final faces = {..._drawn, SeenSign.noOvertaking: plates['no-overtaking']!};
    for (final MapEntry(key: sign, value: face) in faces.entries) {
      for (final d in [40.0, 60.0, 90.0]) {
        final looks = lookAtShapes(picture([Placed(face, 161, 121, d)], noise: 6, blur: 1));
        final sure = looks.where((l) => l.sure >= .8);
        printOnFailure('$sign $d: $looks');
        expect(sure.map((l) => l.sign).toSet(), {sign}, reason: '$d px');
        expect(sure.first.at.x, closeTo(161, d * .2));
        expect(sure.first.at.y, closeTo(121, d * .2));
      }
    }
  });

  test('a limit is no other sign, and nothing is seen in an empty picture', () {
    for (final kmh in ['30', '50', '70', '100']) {
      final frame = picture([Placed(limitSign(kmh), 161, 121, 60)], noise: 6, blur: 1);
      expect(lookAtShapes(frame).where((l) => l.sure >= .8), isEmpty, reason: kmh);
      final seen = lookAtSigns(frame, all: true).where((l) => l.sure >= .8).map((l) => l.what);
      expect(seen.toSet(), {(kmh: int.parse(kmh), sign: null)});
    }
    expect(lookAtShapes(picture(const [], noise: 8)).where((l) => l.sure >= .8), isEmpty);
    expect(lookAtShapes(picture(const [], width: 8, height: 8)), isEmpty);
  });
}
