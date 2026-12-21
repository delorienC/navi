import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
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
    expect(saved?.kmh, 100);
    watch.dispose();

    watch = build();
    watch.start(route);
    await _settle();
    expect(watch.own.sign, liftSign);
    expect(watch.shownLimit, 100);
  });

  test('an old saved limit is not taken up', () async {
    await storage.setOwnLimit(70, 70, now.subtract(const Duration(hours: 13)));
    watch.start(route);
    await _settle();
    expect(watch.own.active, isFalse);
  });

  test('no signs on foot', () async {
    final foot = RoutingService.parseOsrm(osrmNorth(), TravelMode.foot).first;
    watch.start(foot);
    watch.tapSign(70);
    expect(watch.own.active, isFalse);
    expect(watch.signsAvailable, isFalse);
  });
}
