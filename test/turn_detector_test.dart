import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/turn_detector.dart';

const _m = 1 / 111195.0;
LatLng _p(double n, double e) => LatLng(50 + n * _m, 10 + e * _m * 1.5557);

/// A made-up way: north for [a] m, then an arc of [turnDeg] degrees with
/// radius [r], then straight on for [b] m; one point every 4 m.
List<LatLng> _path(double a, double turnDeg, double r, double b) {
  final pts = <LatLng>[];
  var n = 0.0, e = 0.0, h = 0.0;
  void step(double heading) {
    final rad = heading * math.pi / 180;
    n += 4 * math.cos(rad);
    e += 4 * math.sin(rad);
    pts.add(_p(n, e));
  }

  for (var s = 0.0; s < a; s += 4) {
    step(h);
  }
  final arc = (r * turnDeg.abs() * math.pi / 180 / 4).ceil().clamp(1, 1000);
  for (var i = 0; i < arc; i++) {
    h += turnDeg / arc;
    step(h);
  }
  for (var s = 0.0; s < b; s += 4) {
    step(h);
  }
  return pts;
}

bool _fires(List<LatLng> line, {double kmh = 30, int? before, int? after}) {
  final d = TurnDetector();
  var fired = false;
  for (var i = 0; i < line.length; i++) {
    final way = i < line.length ~/ 2 ? before : after;
    fired = d.update(line[i], kmh / 3.6, wayId: way) || fired;
  }
  return fired;
}

void main() {
  group('without road data: only a tight, clear turn at low speed', () {
    test('a junction to the right or to the left ends', () {
      expect(_fires(_path(200, 90, 8, 200)), isTrue);
      expect(_fires(_path(200, -90, 8, 200)), isTrue);
      expect(_fires(_path(200, 70, 8, 200)), isTrue);
    });

    test('a U-turn and a hairpin end nothing', () {
      expect(_fires(_path(200, 180, 5, 200)), isFalse);
      expect(_fires(_path(200, 180, 12, 200)), isFalse);
    });

    test('a wide bend ends nothing, nor does a slight turn', () {
      expect(_fires(_path(200, 90, 25, 200)), isFalse);
      expect(_fires(_path(200, 90, 60, 200)), isFalse);
      expect(_fires(_path(200, 30, 8, 200)), isFalse);
    });

    test('fast driving ends nothing without road data', () {
      expect(_fires(_path(200, 90, 10, 200), kmh: 60), isFalse);
    });

    test('a straight road ends nothing, and a wobbling one neither', () {
      expect(_fires(_path(500, 0, 1, 0)), isFalse);
      final wobble = [for (var i = 0; i < 120; i++) _p(i * 8.0, (i.isEven ? 6.0 : -6.0))];
      expect(_fires(wobble), isFalse);
    });

    test('a turn is not found twice in a row', () {
      final d = TurnDetector();
      var count = 0;
      for (final p in _path(200, 90, 8, 400)) {
        if (d.update(p, 8)) count++;
      }
      expect(count, 1);
    });

    test('a turn is found only after the car drove on straight, not in the middle', () {
      final d = TurnDetector();
      final line = _path(200, 90, 8, 200);
      var firstAt = -1;
      for (var i = 0; i < line.length; i++) {
        if (d.update(line[i], 8) && firstAt < 0) firstAt = i;
      }
      final turnAt = 200 ~/ 4 + 4; // the point after the arc
      expect(firstAt, greaterThan(turnAt));
    });
  });

  group('with road data: another road and a clear change of course', () {
    test('another road after 90 degrees ends, also fast', () {
      expect(_fires(_path(200, 90, 15, 200), kmh: 60, before: 1, after: 2), isTrue);
    });

    test('the same road ends nothing', () {
      expect(_fires(_path(200, 90, 15, 200), before: 1, after: 1), isFalse);
    });

    test('a hairpin on another road ends nothing', () {
      expect(_fires(_path(200, 180, 10, 200), before: 1, after: 2), isFalse);
    });

    test('a small change of course ends nothing', () {
      expect(_fires(_path(200, 40, 15, 200), before: 1, after: 2), isFalse);
    });
  });

  group('a limit set after the turn is not ended by it', () {
    test('the turn was before the limit began', () {
      final d = TurnDetector();
      final line = _path(200, 90, 8, 300);
      var fired = false;
      for (var i = 0; i < line.length; i++) {
        if (i == 70) d.markStart(); // set 20 m after the turn, still in the window
        fired = d.update(line[i], 8) || fired;
      }
      expect(fired, isFalse);
    });

    test('the turn after the limit began ends it', () {
      final d = TurnDetector();
      final line = _path(200, 90, 8, 300);
      var fired = false;
      for (var i = 0; i < line.length; i++) {
        if (i == 30) d.markStart();
        fired = d.update(line[i], 8) || fired;
      }
      expect(fired, isTrue);
    });
  });
}
