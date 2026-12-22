import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _south = LatLng(50.004, 10.0);
const _north = LatLng(50.014, 10.0);

Map<String, Object> _way(int id, double from, double to, Map<String, String> tags) => {
      'type': 'way',
      'id': id,
      'tags': tags,
      'geometry': [
        for (var i = 0; i <= 10; i++) {'lat': from + (to - from) * i / 10, 'lon': 10.0}
      ],
    };

/// Two roads along the route: 100 km/h in the south, 70 in the north.
OverpassService _overpass({String south = '100', String north = '70'}) => OverpassService(
    client: MockClient((_) async => jsonResponse({
          'elements': [
            _way(1, 50.0, 50.009, {'highway': 'primary', 'maxspeed': south}),
            _way(2, 50.009, 50.018, {'highway': 'primary', 'maxspeed': north}),
          ]
        })),
    wait: (_) async {});

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void _drive(SpeedWatch w, LatLng at, {double speed = 20}) {
  w.update(at, 0, speed);
  w.update(at, 0, speed);
}

void main() {
  var now = DateTime(2026, 12, 21, 9);
  final clock = Stopwatch()..start();
  late StorageService storage;
  late int changes;
  late SpeedWatch watch;
  final route = RoutingService.parseOsrm(osrmNorth(ref: 'A 8'), TravelMode.car).first;

  SpeedWatch build({OverpassService? service}) => SpeedWatch(service ?? _overpass(),
      storage: storage,
      now: () => now.add(clock.elapsed),
      onChange: () => changes++,
      blinkFor: const Duration(milliseconds: 200));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 21, 9);
    storage = StorageService();
    changes = 0;
    watch = build();
  });

  tearDown(() => watch.dispose());

  test('a tapped sign replaces the OpenStreetMap value and drives the warning', () async {
    watch.start(route);
    await _settle();
    _drive(watch, _south);
    expect(watch.shownLimit, 100);
    watch.tapSign(80);
    expect(watch.shownLimit, 80);
    watch.update(_south, 0, 90 / 3.6);
    expect(watch.over, isTrue);
  });

  test('release switches the own limit off, also while it blinks, and forgets the saved value', () async {
    watch.start(route);
    await _settle();
    _drive(watch, _south);
    watch.tapSign(80);
    _drive(watch, _north);
    expect(watch.own.blinking, isTrue);
    watch.release();
    expect(watch.own.active, isFalse);
    expect(watch.shownLimit, 70);
    await _settle();
    expect(await storage.ownLimit(), isNull);
    final before = changes;
    watch.release(); // nothing set: nothing changes
    expect(changes, before);
  });

  test('the signs work without OpenStreetMap data', () async {
    watch.start(route);
    watch.tapSign(70);
    _drive(watch, _south);
    expect(watch.shownLimit, 70);
  });

  test('a changed OSM value makes the own sign blink, then the OSM value applies', () async {
    watch.start(route);
    await _settle();
    _drive(watch, _south);
    watch.tapSign(80);
    _drive(watch, _north);
    expect(watch.own.blinking, isTrue);
    expect(watch.shownLimit, 80);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(watch.own.active, isFalse);
    expect(watch.shownLimit, 70);
    expect(changes, greaterThan(1));
    expect(await storage.ownLimit(), isNull);
  });

  test('without OSM data, entering the motorway makes the own sign blink', () async {
    final json = osrmNorth();
    final legs = ((json['routes'] as List).first as Map)['legs'] as List;
    (legs.first as Map)['steps'] = [
      {'distance': 1000.0, 'duration': 120.0, 'name': 'Lindenhofstraße',
        'maneuver': {'type': 'depart', 'location': [10.0, 50.0]}},
      {'distance': 1000.0, 'duration': 40.0, 'name': '', 'ref': 'A 5',
        'maneuver': {'type': 'new name', 'location': [10.0, 50.009]}},
      {'distance': 0.0, 'duration': 0.0, 'name': '',
        'maneuver': {'type': 'arrive', 'location': [10.0, 50.018]}},
    ];
    final twoRoads = RoutingService.parseOsrm(json, TravelMode.car).first;
    watch = build(
        service: OverpassService(
            client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})),
            wait: (_) async {}));
    watch.start(twoRoads);
    await _settle();
    watch.update(_south, 0, 40 / 3.6, along: 400);
    watch.tapSign(50);
    watch.update(_north, 0, 50 / 3.6, along: 1500);
    expect(watch.roadClass, RoadClass.motorway);
    expect(watch.own.blinking, isTrue);
  });

  test('tapping again while it blinks keeps the own value', () async {
    watch.start(route);
    await _settle();
    _drive(watch, _south);
    watch.tapSign(80);
    _drive(watch, _north);
    watch.tapSign(80);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(watch.own.sign, 80);
    expect(watch.shownLimit, 80);
  });

  test('the road class comes from the road, else from the road number', () async {
    watch.start(route);
    expect(watch.roadClass, RoadClass.rural);
    watch.update(_south, 0, 10); // no data yet: the step says A 8
    expect(watch.roadClass, RoadClass.motorway);
    await _settle();
    _drive(watch, _south);
    expect(watch.roadClass, RoadClass.rural);
  });

  test('an own limit survives a new route but not the end of the navigation', () async {
    watch.start(route);
    watch.tapSign(60);
    watch.start(route);
    expect(watch.own.sign, 60);
    watch.stop();
    expect(watch.own.active, isFalse);
    expect(await storage.ownLimit(), isNull);
  });

  test('the limit is saved and taken up again after a restart', () async {
    watch.start(route);
    watch.tapSign(liftSign);
    await _settle();
    final saved = await storage.ownLimit();
    expect(saved?.sign, liftSign);
    expect(saved?.kmh, -1); // lifting is saved without a number
    watch.dispose();

    watch = build();
    watch.start(route);
    await _settle();
    expect(watch.own.sign, liftSign);
    expect(watch.shownLimit, isNull);
  });

  test('an old saved limit is not taken up', () async {
    await storage.setOwnLimit(70, 70, now.subtract(const Duration(hours: 2)));
    watch.start(route);
    await _settle();
    expect(watch.own.active, isFalse);
  });

  test('a limit saved half an hour ago is taken up, one of two hours is not', () async {
    await storage.setOwnLimit(70, 70, now.subtract(const Duration(minutes: 30)));
    watch.start(route);
    await _settle();
    expect(watch.own.sign, 70);
  });

  group('stretches', () {
    Future<OwnTrail> only() async {
      await _settle();
      final trails = await storage.ownTrails();
      expect(trails, hasLength(1));
      return trails.single;
    }

    test('switching off by a tap saves value, class, start, end and time', () async {
      watch.start(route);
      await _settle();
      _drive(watch, _south);
      watch.tapSign(80);
      watch.update(const LatLng(50.006, 10.0), 0, 20);
      watch.tapSign(80);
      expect(watch.own.active, isFalse);
      final t = await only();
      expect(t.sign, 80);
      expect(t.kmh, 80);
      expect(t.roadClass, RoadClass.rural);
      expect(t.from, _south);
      expect(t.to, const LatLng(50.006, 10.0));
      expect(await storage.ownLimit(), isNull);
    });

    test('a fall back after the blinking ends where the blinking began', () async {
      watch.start(route);
      await _settle();
      _drive(watch, _south);
      watch.tapSign(80);
      _drive(watch, _north); // the map value changes here: blinking begins
      watch.update(const LatLng(50.016, 10.0), 0, 20);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(watch.own.active, isFalse);
      final t = await only();
      expect(t.from, _south);
      expect(t.to, _north);
    });

    test('the end of the navigation ends it at the last position', () async {
      watch.start(route);
      await _settle();
      _drive(watch, _south);
      watch.tapSign(60);
      watch.update(const LatLng(50.005, 10.0), 0, 20);
      watch.stop();
      final t = await only();
      expect(t.to, const LatLng(50.005, 10.0));
    });

    test('another sign closes the first stretch and opens a new one', () async {
      watch.start(route);
      await _settle();
      _drive(watch, _south);
      watch.tapSign(60);
      watch.update(const LatLng(50.005, 10.0), 0, 20);
      watch.tapSign(80);
      await _settle();
      expect((await storage.ownTrails()).single.sign, 60);
      watch.stop();
      await _settle();
      expect((await storage.ownTrails()).map((t) => t.sign), [60, 80]);
    });

    test('only the last 500 stretches are kept', () async {
      final trail = OwnTrail(
          sign: 70,
          kmh: 70,
          roadClass: RoadClass.rural,
          from: null,
          to: null,
          startedAt: now,
          endedAt: now);
      for (var i = 0; i < StorageService.maxOwnTrails + 3; i++) {
        await storage.addOwnTrail(OwnTrail(
            sign: i,
            kmh: trail.kmh,
            roadClass: trail.roadClass,
            from: null,
            to: null,
            startedAt: now,
            endedAt: now));
      }
      final trails = await storage.ownTrails();
      expect(trails, hasLength(StorageService.maxOwnTrails));
      expect(trails.first.sign, 3);
      expect(trails.last.sign, StorageService.maxOwnTrails + 2);
    });
  });

  test('without data and road number the class is guessed from the speed', () async {
    final plain = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;
    watch.start(plain);
    const off = LatLng(50.001, 10.01);
    watch.update(off, 0, 10); // 36 km/h
    expect(watch.roadClass, RoadClass.urban);
    watch.update(off, 0, 17); // 61 km/h: stays urban (hysteresis)
    expect(watch.roadClass, RoadClass.urban);
    watch.update(off, 0, 19); // 68 km/h
    expect(watch.roadClass, RoadClass.rural);
    watch.update(off, 0, 16); // 58 km/h: stays rural
    expect(watch.roadClass, RoadClass.rural);
  });

  test('no signs on foot', () async {
    final foot = RoutingService.parseOsrm(osrmNorth(), TravelMode.foot).first;
    watch.start(foot);
    watch.tapSign(70);
    expect(watch.own.active, isFalse);
    expect(watch.signsAvailable, isFalse);
  });

  group('remembered stretches', () {
    const metre = 1 / 111195.0;
    LatLng at(double m) => LatLng(50 + m * metre, 10.0);
    void driveTo(double m) => watch.update(at(m), 0, 14, along: m);

    Future<void> setOn(double from, double to, int sign) async {
      watch.start(route);
      await _settle();
      driveTo(from);
      watch.tapSign(sign);
      driveTo(to);
      watch.tapSign(sign); // off
      watch.stop();
      await _settle();
    }

    test('on a later drive the own limit is set again on the same stretch and goes at its end',
        () async {
      await setOn(300, 800, 30);
      watch.start(route);
      await _settle();
      driveTo(100);
      expect(watch.own.active, isFalse);
      driveTo(400);
      expect(watch.own.sign, 30);
      expect(watch.shownLimit, 30);
      driveTo(900);
      expect(watch.own.active, isFalse);
    });

    test('switching a remembered limit off forgets the stretch', () async {
      await setOn(300, 800, 30);
      watch.start(route);
      await _settle();
      driveTo(400);
      watch.tapSign(30);
      await _settle();
      expect(watch.own.active, isFalse);
      expect(await storage.ownTrails(), isEmpty);
      driveTo(500);
      expect(watch.own.active, isFalse);
    });

    test('setting the same stretch again replaces the old one', () async {
      await setOn(300, 800, 30);
      await setOn(310, 790, 50);
      final trails = await storage.ownTrails();
      expect(trails.single.sign, 50);
    });

    test('the driven way is saved thinned out, and a limit then holds up to a turn', () async {
      watch.start(route);
      await _settle();
      driveTo(300);
      watch.tapSign(30);
      for (var m = 300.0; m <= 800; m += 5) {
        driveTo(m);
      }
      watch.tapSign(30); // off
      watch.stop();
      await _settle();
      final saved = (await storage.ownTrails()).single;
      expect(saved.path.length, inInclusiveRange(20, 30));

      watch.start(route);
      await _settle();
      driveTo(400);
      expect(watch.own.sign, 30);
    });
  });
}
