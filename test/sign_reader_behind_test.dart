import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';

import 'support/drawn_signs.dart';
import 'support/read_signs.dart';

/// Signs one behind the other: those farther away stand in the free middle of the arch.
void main() {
  setUpAll(loadPlates);

  const w = 1632, h = 1224;
  // The road ends in the middle of the whole picture; a sign 4 m beside the car and 1 m
  // higher than the camera, 60 cm wide.
  Placed post(String kmh, double metres, {double side = 4}) {
    const f = 1166.0;
    return Placed(limitSign(kmh), w / 2 + f * side / metres, h / 2 - f / metres, f * .6 / metres);
  }

  for (final rotation in [0, 90, 180, 270]) {
    for (final side in [-4.0, 4.0]) {
      test('70, 50 and 30, each 10 m behind the last, $side m beside, turned by $rotation', () {
        final signs = [post('30', 38, side: side), post('50', 28, side: side), post('70', 18, side: side)];
        final f = picture(signs, width: w, height: h, rotation: rotation, noise: 6);
        final read = {for (final l in readLimits(f, arch: SignArch.numbers())) l.kmh};
        expect(read, {70, 50, 30});
      });
    }
  }

  test('what is on the lorry ahead is still not read, with a sign at the road or without', () {
    final sticker = Placed(limitSign('80'), w / 2 + 20, h / 2 + 90, 50);
    for (final signs in [
      [sticker],
      [sticker, post('70', 18)],
    ]) {
      final f = picture(signs, width: w, height: h, noise: 6);
      expect([for (final l in readLimits(f, arch: SignArch.numbers())) l.kmh], isNot(contains(80)));
    }
  });

  test('a sign is told once, though the strip reaches back to it', () {
    final f = picture([post('70', 18)], width: w, height: h, noise: 6);
    expect(readLimits(f, arch: SignArch.numbers()), hasLength(1));
  });
}
