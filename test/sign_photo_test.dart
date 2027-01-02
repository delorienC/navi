import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/sign_reader/sign_view.dart';

import 'support/drawn_signs.dart';
import 'support/read_signs.dart';

/// The whole photo is blurred where the road is before anything keeps it.
void main() {
  /// Fine stripes everywhere, as a number plate has them.
  Rgb stripes(int x, int y) => x ~/ 4 % 2 == 0 ? white : black;

  for (final rotation in [0, 90, 180, 270]) {
    test('the road is in coarse squares, the sign and the edges stay clear, turned by $rotation', () {
      final f = picture(const [], width: 1280, height: 960, rotation: rotation, background: stripes);
      final photo = reader.photo(f, arch: SignArch.numbers());
      expect((photo.wide, photo.tall), (640, 288), reason: 'half as large, the upper 60 %');

      /// How much one pixel differs from the one beside it.
      double rough(int left, int top) {
        var sum = 0;
        for (var y = top; y < top + 16; y++) {
          for (var x = left; x < left + 16; x++) {
            sum += (photo.bytes[y * photo.wide + x] - photo.bytes[y * photo.wide + x + 1]).abs();
          }
        }
        return sum / 256;
      }

      expect(rough(300, 250), lessThan(8), reason: 'the car ahead');
      expect(rough(320, 200), lessThan(8));
      expect(rough(20, 250), greaterThan(30), reason: 'the roadside');
      expect(rough(600, 100), greaterThan(30));
      expect(rough(320, 40), greaterThan(30), reason: 'above the road');
    });
  }

  test('a sign over the road stays clear with the plate below it', () {
    final f = picture(const [], width: 1280, height: 960, background: stripes);
    final photo = reader.photo(f, arch: SignArch.numbers(), at: const [SignSpot(640, 440, 40)]);
    int differs(int x, int y) => [
      for (var i = 0; i < 8; i++) (photo.bytes[y * photo.wide + x + i] - photo.bytes[y * photo.wide + x + i + 1]).abs(),
    ].reduce((a, b) => a + b);
    expect(differs(316, 220), greaterThan(100), reason: 'the sign');
    expect(differs(316, 255), greaterThan(100), reason: 'the plate');
    expect(differs(250, 275), lessThan(60), reason: 'the road beside it');
  });

  test('a ring on the road, such as a rear light, keeps nothing clear below it', () {
    final f = picture(const [], width: 1280, height: 960, background: stripes);
    final photo = reader.photo(f, arch: SignArch.numbers(), at: const [SignSpot(640, 490, 16)]);
    final below = 262 * photo.wide + 316;
    expect({for (var i = 0; i < 8; i++) photo.bytes[below + i]}.length, lessThan(3));
  });

  test('the squares begin well above the end of the road: the phone may be tilted', () {
    final f = picture(const [], width: 1280, height: 960, background: stripes);
    final photo = reader.photo(f, arch: SignArch.numbers());
    expect({for (var i = 0; i < 8; i++) photo.bytes[190 * photo.wide + 322 + i]}, hasLength(1));
  });

  for (final (rotation, wide, tall, x, y) in const [
    (0, 1000, 600, 800.0, 150.0),
    (90, 600, 1000, 150.0, 200.0),
    (180, 1000, 600, 200.0, 450.0),
    (270, 600, 1000, 450.0, 800.0),
  ]) {
    test('the frame is where the sign is in the upright photo, turned by $rotation', () {
      final SignLook look = (
        ring: SignSpot(x, y, 20),
        what: (kmh: 70, sign: null),
        sure: 1,
        chance: 1,
        wide: 1,
        plate: null,
        plateSure: 0,
      );
      final view = SignView([look], width: wide, height: tall, rotation: rotation, photo: 7);
      final (:id, :box) = view.photoOf(look)!;
      expect(id, 7);
      expect([box.x, box.y, box.r], [closeTo(.8, 1e-9), closeTo(.25, 1e-9), closeTo(.02, 1e-9)]);
      expect(SignView([look], width: wide, height: tall, rotation: rotation).photoOf(look), isNull);
    });
  }
}
