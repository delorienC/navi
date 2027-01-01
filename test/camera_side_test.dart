import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_side.dart';
import 'package:navi/logic/sign_sightings.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/speed_way.dart';

import 'support/sign_looks.dart';

LatLng _at(double north, [double east = 0]) => LatLng(50 + north / 111195, 10 + east / 71475);

SpeedWay _way(String kind, List<LatLng> line, {int? kmh, String oneway = 'yes'}) => SpeedWay.fromTags(
  Object.hash(line.first, line.last),
  line,
  {'highway': kind, 'oneway': oneway, 'maxspeed': ?kmh?.toString()},
);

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

  group('an exit that begins far behind its signs', () {
    final ways = [
      _way('trunk', [_at(-500), _at(2000)], kmh: 80),
      _way('trunk_link', [_at(0), _at(40, 8)], kmh: 60),
      _way('trunk_link', [_at(40, 8), _at(200, 90)], kmh: 40),
    ];

    test('its limits, also the later ones, are for the exit only', () {
      expect(others(-122, look: sign(60), ways: ways), isTrue);
      expect(others(-100, look: sign(40), ways: ways), isTrue);
      expect(others(-122, look: sign(60), ways: ways, route: [_at(-500), _at(0), _at(40, 8), _at(200, 90)]), isFalse);
    });

    test('another limit, one of the road, and one too far before it are for all', () {
      expect(others(-122, look: sign(100), ways: ways), isFalse);
      expect(others(-122, look: sign(80), ways: ways), isFalse);
      expect(others(-300, look: sign(60), ways: ways), isFalse);
    });

    test('without the limit of the road nobody can tell', () {
      expect(others(-122, look: sign(60), ways: [road, ...ways.skip(1)]), isFalse);
    });
  });

  group('on the left', () {
    final own = _way('secondary', [_at(-500), _at(2000)], kmh: 70);

    test('signs close behind each other at the edge of the road are for all', () {
      final oncoming = _way('secondary', [_at(2000, -10), _at(-500, -10)], kmh: 70);
      final ramp = _way('motorway_link', [_at(20, 2), _at(200, 60)], kmh: 70);
      for (final kmh in [70, 50, 30]) {
        expect(
          others(0, look: sign(kmh), aside: -4, ways: [own, oncoming, ramp]),
          isFalse,
          reason: '$kmh',
        );
      }
    });

    test('beside another carriageway to the same side they may be for that one', () {
      final beside = _way('primary', [_at(-500, -11), _at(2000, -11)], kmh: 50);
      expect(others(0, look: sign(50), aside: -5, ways: [own, beside]), isTrue);
      expect(
        others(0, look: sign(70), aside: -5, ways: [own, beside]),
        isFalse,
        reason: 'the limit of this road',
      );
      expect(others(0, look: sign(50), aside: 5, ways: [own, beside]), isFalse);
    });

    test('the next piece of the same road and a road for both ways are none', () {
      final pieces = [
        _way('secondary', [_at(-500), _at(5)], kmh: 70),
        _way('secondary', [_at(5), _at(900)], kmh: 70),
        _way('residential', [_at(-500, -11), _at(900, -11)], kmh: 30, oneway: 'no'),
      ];
      expect(others(0, look: sign(30), aside: -5, ways: pieces), isFalse);
    });
  });

  test('an arrow below it: only for those who turn off', () {
    for (final kind in [PlateKind.left, PlateKind.right]) {
      final twice = SignSightings();
      for (var i = 0; i < 2; i++) {
        twice.add([sign(60, plate: (kind: kind, value: 0))], DateTime(2026).add(Duration(milliseconds: 150 * i)));
      }
      final read = twice.open.single..aside = 4;
      expect(CameraSide.maybeForOthers(read, at: _at(600), heading: 0, ways: [road]), isTrue);
      expect(
        CameraSide.maybeForOthers(
          read,
          at: _at(20),
          heading: 0,
          ways: [road, exit],
          route: [_at(-500), _at(0), _at(100, 15), _at(200, 60)],
        ),
        isFalse,
        reason: 'the route takes the exit',
      );
    }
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
