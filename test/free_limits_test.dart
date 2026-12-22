import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre * 1.55);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  late StorageService storage;
  late SpeedWatch watch;
  late RouteResult route;

  SpeedWatch build() => SpeedWatch(
        OverpassService(
            client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})),
            wait: (_) async {}),
        storage: storage,
      );

  Map<String, dynamic> way(int id, double lon, String speed) => {
        'type': 'way',
        'id': id,
        'tags': {'highway': 'primary', 'maxspeed': speed},
        'geometry': [
          for (var i = 0; i <= 10; i++) {'lat': 50.0 + 0.02 * i / 10, 'lon': lon}
        ],
      };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    route = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;
    watch = build();
  });

  tearDown(() => watch.dispose());

  group('Befund 3: a limit set without network shows on the map at once', () {
    test('with a route, on the route', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(300), 0, 14, along: 300);
      watch.tapSign(80);
      expect(watch.marks.map((m) => m.kmh), [80]);
    });

    test('with a route, beside it (left the route)', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(300), 0, 14, along: 300);
      watch.onRouteState(offRoute: true);
      watch.update(_at(400, east: 300), 90, 14, along: 300);
      watch.tapSign(60);
      expect(watch.marks.map((m) => m.kmh), [60]);
      expect(watch.shownLimit, 60);
    });

    test('without a route (no destination)', () async {
      watch.startFree();
      watch.update(_at(300), 0, 14);
      watch.tapSign(70);
      expect(watch.own.sign, 70);
      expect(watch.marks.map((m) => m.kmh), [70]);
      expect(watch.shownLimit, 70);
    });

    test('after the route ended (arrived) the driver sets a limit and it holds', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(300), 0, 14, along: 300);
      watch.stop();
      watch.startFree();
      watch.update(_at(320), 0, 14);
      watch.tapSign(70);
      expect(watch.marks.map((m) => m.kmh), [70]);
    });
  });

  group('beside the route the roads around the car are loaded', () {
    test('a road that is not on the route gives its limit after leaving the route', () async {
      watch = SpeedWatch(
          OverpassService(
              client: MockClient((_) async =>
                  jsonResponse({'elements': [way(1, 10.0, '100'), way(2, 10.01, '30')]})),
              wait: (_) async {}),
          storage: storage);
      watch.start(route);
      await _settle();
      for (var i = 0; i < 3; i++) {
        watch.update(_at(300.0 + i), 0, 14, along: 300);
      }
      expect(watch.shownLimit, 100);
      final side = LatLng(50.003, 10.01);
      watch.onRouteState(offRoute: true);
      watch.update(side, 0, 14, along: 300);
      await _settle();
      for (var i = 0; i < 3; i++) {
        watch.update(LatLng(50.0035 + i * 1e-5, 10.01), 0, 14, along: 300);
      }
      expect(watch.shownLimit, 30);
    });

    test('on the route nothing extra is loaded', () async {
      var requests = 0;
      watch = SpeedWatch(
          OverpassService(
              client: MockClient((_) async {
                requests++;
                return jsonResponse({'elements': [way(1, 10.0, '100')]});
              }),
              wait: (_) async {}),
          storage: storage);
      watch.start(route);
      await _settle();
      final before = requests;
      watch.update(_at(300), 0, 14, along: 300);
      watch.update(_at(320), 0, 14, along: 320);
      await _settle();
      expect(requests, before);
    });
  });

  group('a new route after leaving the old one', () {
    test('a limit set beside the route holds and stays on the map when the new route comes', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(300), 0, 14, along: 300);
      watch.onRouteState(offRoute: true);
      watch.update(_at(400, east: 300), 90, 14, along: 300);
      watch.tapSign(60);
      final newRoute = RoutingService.parseOsrm(osrmNorth(ref: 'K 5'), TravelMode.car).first;
      watch.start(newRoute); // the new calculation arrives
      watch.onRouteState(offRoute: false);
      watch.update(_at(400, east: 300), 0, 14, along: 20);
      expect(watch.own.sign, 60);
      expect(watch.shownLimit, 60);
      expect(watch.marks.map((m) => m.kmh), [60]);
    });

    test('and it is measured from the new route: a turn of the new route ends it', () async {
      watch.start(route);
      await _settle();
      watch.update(_at(3000), 0, 14, along: 3000); // far along the old route
      watch.tapSign(60);
      final json = osrmNorth();
      final legs = ((json['routes'] as List).first as Map)['legs'] as List;
      (legs.first as Map)['steps'] = [
        {'distance': 500.0, 'duration': 30.0, 'name': 'A', 'maneuver': {'type': 'depart', 'location': [10.0, 50.0]}},
        {'distance': 500.0, 'duration': 30.0, 'name': 'B', 'maneuver': {'type': 'turn', 'modifier': 'left', 'location': [10.0, _at(500).latitude]}},
        {'distance': 0.0, 'duration': 0.0, 'name': '', 'maneuver': {'type': 'arrive', 'location': [10.0, 50.018]}},
      ];
      watch.start(RoutingService.parseOsrm(json, TravelMode.car).first);
      watch.update(_at(100), 0, 14, along: 100);
      watch.update(_at(530), 0, 14, along: 530);
      expect(watch.own.active, isFalse);
    });
  });
}
