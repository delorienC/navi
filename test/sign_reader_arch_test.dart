import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';
import 'package:navi/services/sign_reader/sign_view.dart';

import 'support/drawn_signs.dart';
import 'support/read_signs.dart';

/// Limits are looked for in an arch over the road only: right, above and left.
void main() {
  setUpAll(loadPlates);

  for (final rotation in [0, 90, 180, 270]) {
    test('at the sides and above it is read, on the road ahead not, turned by $rotation', () {
      const w = 640, h = 480;
      List<int> at(double x, double y) {
        final frame = picture([Placed(limitSign('70'), x, y, 44)], width: w, height: h, rotation: rotation, noise: 6);
        return [for (final l in readLimits(frame, arch: SignArch.numbers())) l.kmh];
      }

      expect(at(w - 60, 230), [70], reason: 'at the right edge');
      expect(at(60, 230), [70], reason: 'at the left edge');
      expect(at(320, 40), [70], reason: 'above the road');
      expect(at(320, 250), isEmpty, reason: 'on the lorry ahead');
      expect(at(320, 90), isEmpty, reason: 'just under the top of the free middle');
      expect(at(320 - 72, 75), [70], reason: 'beside its round top');
      expect(at(320 - 60, 230), isEmpty, reason: 'on the road, left');
      expect(at(320 + 60, 230), isEmpty, reason: 'on the road, right');
      expect(at(320, 440), isEmpty, reason: 'on the bonnet');
    });

    test('the free middle goes where the driver says the road ends, turned by $rotation', () {
      const w = 640, h = 480;
      final (:end, :off) = SignArch.endAt(Offset(.5 + 90 / w, (400 - 40) / h), w.toDouble(), h.toDouble());
      expect(off, isNull);
      bool read(double x, double y) {
        final frame = picture([Placed(limitSign('70'), x, y, 44)], width: w, height: h, rotation: rotation, noise: 6);
        return readLimits(frame, arch: SignArch.numbers(end)).isNotEmpty;
      }

      expect(read(320 + 90, 250), isFalse, reason: 'on the road, which is further right');
      expect(read(320 + 90 + 72, 75 - 40), isTrue, reason: 'beside its round top');
      expect(read(320 - 60, 230), isTrue, reason: 'left of the road');
      expect(read(320 + 90, 75), isFalse, reason: 'the top went up with it');
      expect(read(w - 45, 230), isTrue, reason: 'at the right edge');
    });

    test('left and right of the camera are told apart, turned by $rotation', () {
      double aside(double x) {
        final f = picture([Placed(limitSign('70'), x, 100, 60)], rotation: rotation, noise: 6);
        final look = reader.look(f, all: false).firstWhere((l) => l.sure > .9);
        return SignView([look], width: f.width, height: f.height, rotation: rotation).aside(look);
      }

      expect(aside(260), closeTo(1, .15));
      expect(aside(60), closeTo(-1, .15));
    });
  }

  test('the place of the road: where the middle is, and as near to an edge as it may be', () {
    for (final (w, h) in [(480.0, 384.0), (640.0, 288.0)]) {
      final middle = SignArch.of(w, h).road;
      expect(SignArch.endAt(middle, w, h), (end: Offset.zero, off: null));
      for (final (at, off) in [
        (Offset(0, middle.dy), RoadOff.left),
        (Offset(1, middle.dy), RoadOff.right),
        (const Offset(.5, 0), RoadOff.above),
        (const Offset(.5, 1), RoadOff.below),
      ]) {
        final found = SignArch.endAt(at, w, h);
        expect(found.off, off);
        final again = SignArch.of(w, h, found.end);
        expect(SignArch.endAt(again.road, w, h).end.dx, closeTo(found.end.dx, 1e-9));
        expect(again.gap.left, greaterThan(0), reason: '$off: signs are still looked for on both sides');
        expect(again.gap.right, lessThan(1));
        expect(again.gap.top, greaterThanOrEqualTo(0));
      }
    }
    for (var turns = 0; turns < 4; turns++) {
      const at = Offset(.2, .7);
      final back = SignArch.upright(SignArch.lying(at, turns), turns);
      expect((back - at).distance, lessThan(1e-9));
    }
  });

  test('a sign turned away is narrower', () {
    double wide(double by) {
      final face = limitSign('70');
      final f = picture([Placed((x, y) => face(x / by, y), 161, 121, 70)], noise: 4);
      return reader.look(f, all: false).reduce((a, b) => a.chance > b.chance ? a : b).wide;
    }

    expect(wide(1), closeTo(1, .08));
    expect(wide(.65), lessThan(.75));
  });

  test('how bright and how sharp the picture is', () {
    scene(double light, int blur) =>
        picture([for (var x = 40.0; x < 300; x += 60) Placed(limitSign('30'), x, 100, 50)], light: light, blur: blur);
    final day = reader.sight(scene(1, 0)), night = reader.sight(scene(.04, 0));
    expect(day.light, greaterThan(100));
    expect(night.light, lessThan(10));
    final soft = reader.sight(scene(1, 8));
    expect(day.sharp, greaterThan(.6));
    expect(soft.sharp, lessThan(day.sharp - .2));
    expect(day.grain, lessThan(3));
    expect(reader.sight(picture(const [], noise: 0)).sharp, -1, reason: 'an empty sky tells nothing');
  });
}
