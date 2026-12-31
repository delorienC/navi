import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_side.dart';
import 'package:navi/logic/sign_sightings.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/speed_way.dart';

import 'support/sign_looks.dart';

LatLng _at(double north, [double east = 0]) => LatLng(50 + north / 111195, 10 + east / 71475);

SpeedWay _way(String kind, List<LatLng> line) =>
    SpeedWay.fromTags(line.first.hashCode, line, {'highway': kind, 'oneway': 'yes'});

void main() {
  final road = _way('motorway', [_at(-500), _at(2000)]);
  final exit = _way('motorway_link', [_at(0), _at(100, 15), _at(200, 60)]);

  /// Whether the sign at [north] may be for others.
  bool others(double north, {SignLook? look, double aside = 5, List<SpeedWay>? ways, List<LatLng>? route}) =>
      CameraSide.maybeForOthers(
        SignSighting(look ?? sign(70), DateTime(2026), _at(north))
          ..what = (look ?? sign(70)).what
          ..aside = aside,
        at: _at(north),
        heading: 0,
        ways: ways ?? [road, exit],
        route: route,
      );

  test('on the right beside an exit it may be for the exit', () {
    expect(others(20), isTrue);
    expect(others(140), isTrue, reason: 'the slip road runs beside the road for a while');
    expect(others(-20), isTrue, reason: 'just before it');
  });

  test('before the exit, long after it and on the left it is for all', () {
    expect(others(-60), isFalse);
    expect(others(200), isFalse);
    expect(others(20, aside: -5), isFalse);
    expect(others(20, ways: [road]), isFalse);
  });

  test('a slip road that joins the road, or one of the other side, is no exit', () {
    expect(
      others(
        20,
        ways: [
          road,
          _way('motorway_link', [_at(-200, 60), _at(-100, 15), _at(0)]),
        ],
      ),
      isFalse,
    );
    expect(
      others(
        20,
        ways: [
          road,
          _way('motorway_link', [_at(0, -30), _at(-100, -45)]),
        ],
      ),
      isFalse,
    );
  });

  test('when the route takes the exit its signs are for this car', () {
    expect(others(20, route: [_at(-500), _at(0), _at(100, 15), _at(200, 60)]), isFalse);
    expect(others(20, route: [_at(-500), _at(2000)]), isTrue);
  });

  test('turned away or far beside the road it is for another road', () {
    expect(others(600, look: sign(70, wide: .6)), isTrue);
    expect(others(600, aside: 20), isTrue);
    expect(others(600, aside: -20), isTrue);
    expect(others(600, look: sign(70, wide: .85)), isFalse);
  });

  test('only limits are asked about', () {
    expect(others(20, look: shape(SeenSign.giveWay)), isFalse);
  });

  group('a sign that is no limit', () {
    bool elsewhere(SignLook look, double aside) => CameraSide.elsewhere(
      SignSighting(look, DateTime(2026), _at(0))
        ..what = look.what
        ..aside = aside,
    );

    test('"no entry" is never for the car that drives past it', () {
      for (final aside in [-9.0, -2.0, 3.0]) {
        expect(elsewhere(shape(SeenSign.noEntry), aside), isTrue, reason: '$aside');
      }
    });

    test('signs about who goes first are for this road only on the right', () {
      for (final s in [SeenSign.giveWay, SeenSign.stop, SeenSign.priority, SeenSign.priorityRoad]) {
        expect(elsewhere(shape(s), -5), isTrue, reason: s.name);
        expect(elsewhere(shape(s), -.5), isFalse, reason: s.name);
        expect(elsewhere(shape(s), 4), isFalse, reason: s.name);
      }
    });

    test('other signs count on the left, too, but not far beside the road', () {
      for (final s in [SeenSign.noOvertaking, SeenSign.allEnd, SeenSign.danger]) {
        expect(elsewhere(shape(s), -8), isFalse, reason: s.name);
        expect(elsewhere(shape(s), 16), isTrue, reason: s.name);
        expect(elsewhere(shape(s), -16), isTrue, reason: s.name);
      }
    });

    test('limits are not judged here', () {
      expect(elsewhere(sign(70), 20), isFalse);
    });
  });
}
