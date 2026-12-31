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
        return [for (final l in readLimits(frame, arch: SignArch.numbers)) l.kmh];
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
