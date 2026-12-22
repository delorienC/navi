import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/town_gate_detector.dart';
import 'package:navi/services/town_gate.dart';

const _metre = 1 / 111195.0;
LatLng _at(double north, [double east = 0]) =>
    LatLng(50 + north * _metre, 10 + east * _metre / 0.6428);

final _gate = TownGate(_at(0), 0);

/// One fix per second at [kmh], starting [first] metres before the border.
List<GateHit> _drive(double kmh, double first, {bool back = false, double east = 0}) {
  final d = TownGateDetector();
  final step = kmh / 3.6, sign = back ? -1 : 1;
  return [
    for (var m = -first; m < 300; m += step)
      ?d.update(_at(sign * m, east), back ? 180 : 0, [_gate]),
  ];
}

void main() {
  // The phone gives one fix per second: at 130 km/h they lie 36 m apart.
  for (final kmh in [30.0, 50.0, 70.0, 100.0, 130.0]) {
    test('at $kmh km/h the border is never missed and counts once, both ways', () {
      for (var first = 200.0; first < 240; first += 3) {
        for (final east in [0.0, 12.0, 20.0]) {
          final there = _drive(kmh, first, east: east);
          expect(there.map((h) => h.entering), [true], reason: 'start $first, $east m aside');
          final back = _drive(kmh, first, back: true, east: east);
          expect(back.map((h) => h.entering), [false], reason: 'back $first, $east m aside');
        }
      }
    });
  }

  test('a parallel road 60 m away does not count', () {
    expect(_drive(100, 200, east: 60), isEmpty);
  });

  test('a single jump over the border and back does not count', () {
    final d = TownGateDetector();
    final hits = [
      for (final m in [-90.0, -80.0, 45.0, -60.0, -50.0]) ?d.update(_at(m), 0, [_gate]),
    ];
    expect(hits, isEmpty);
  });
}
