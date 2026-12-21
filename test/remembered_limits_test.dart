import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/remembered_limits.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres, {double east = 0}) => LatLng(50 + metres * _m, 10 + east * _m * 1.556);

OwnTrail _trail(LatLng? from, LatLng? to, {int sign = 50}) => OwnTrail(
    sign: sign,
    kmh: sign,
    roadClass: RoadClass.urban,
    from: from,
    to: to,
    startedAt: DateTime(2026, 12, 20),
    endedAt: DateTime(2026, 12, 20));

void main() {
  final points = [_at(0), _at(2000)];
  final cumulative = cumulativeDistances(points);

  test('a stretch on the route in the driving direction is found', () {
    final found = rememberedStretches(points, cumulative, [_trail(_at(500), _at(900))]);
    expect(found.single.start, closeTo(500, 1));
    expect(found.single.end, closeTo(900, 1));
    expect(found.single.contains(700), isTrue);
    expect(found.single.contains(950), isFalse);
  });

  test('the same road the other way round does not count', () {
    expect(rememberedStretches(points, cumulative, [_trail(_at(900), _at(500))]), isEmpty);
  });

  test('a stretch on another road does not count', () {
    expect(rememberedStretches(points, cumulative, [_trail(_at(500, east: 200), _at(900, east: 200))]),
        isEmpty);
  });

  test('a stretch without its start is left out', () {
    expect(rememberedStretches(points, cumulative, [_trail(null, _at(900))]), isEmpty);
  });

  test('the newest stretch comes first', () {
    final found = rememberedStretches(
        points, cumulative, [_trail(_at(500), _at(900), sign: 30), _trail(_at(510), _at(890))]);
    expect(found.map((s) => s.trail.sign), [50, 30]);
  });

  test('stretches with ends within 30 m are the same', () {
    expect(sameStretch(_trail(_at(500), _at(900)), _trail(_at(520), _at(880))), isTrue);
    expect(sameStretch(_trail(_at(500), _at(900)), _trail(_at(500), _at(1000))), isFalse);
  });
}
