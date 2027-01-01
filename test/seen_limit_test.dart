import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/seen_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

LatLng _at(double north, [double east = 0]) => LatLng(50 + north / 111195, 10 + east / 71475);

Map<String, Object> _way(int id, String kind, int kmh, double from, double to) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': kind, 'maxspeed': '$kmh', 'oneway': 'yes'},
  'geometry': [
    for (final m in [from, (from + to) / 2, to]) {'lat': _at(m).latitude, 'lon': 10.0},
  ],
};

void main() {
  group('the limits the camera has read', () {
    /// Drives north over [ways] in a free drive; the sign [kmh] stands at [sign]. Gives the
    /// limit shown at each of [asked].
    Future<List<int?>> drive(
      List<Map<String, Object>> ways,
      int kmh, {
      required double sign,
      required List<double> asked,
      bool seen = true,
      RouteResult? route,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final w = SpeedWatch(
        OverpassService(client: MockClient((_) async => jsonResponse({'elements': ways})), wait: (_) async {}),
        storage: StorageService(),
      );
      route == null ? w.startFree() : w.start(route);
      w.update(_at(0), 0, 20);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final out = <int?>[];
      for (var m = 0.0; m <= asked.last; m += 10) {
        w.update(_at(m), 0, 20, along: m);
        if (m == sign) w.tapSign(kmh, seen: seen);
        if (asked.contains(m)) out.add(w.shownLimit);
      }
      w.dispose();
      return out;
    }

    test('another value of the map on the same road does not end it', () async {
      final ways = [_way(1, 'secondary', 50, -100, 220), _way(2, 'secondary', 70, 220, 900)];
      expect(await drive(ways, 30, sign: 200, asked: [210, 300, 800]), [30, 30, 30]);
    });

    test('that of an exit ends with the exit', () async {
      final ways = [_way(1, 'motorway_link', 60, -100, 500), _way(2, 'secondary', 70, 500, 1500)];
      expect(await drive(ways, 40, sign: 200, asked: [300, 490, 560, 900]), [40, 40, 70, 70]);
      expect(await drive(ways, 40, sign: 200, asked: [490, 900], seen: false), [40, 40], reason: 'the driver said it');
    });

    test('one before a ramp goes on along it while the map has a higher one, and ends with it', () async {
      final ways = [
        _way(1, 'secondary', 70, -100, 400),
        _way(2, 'motorway_link', 70, 400, 800),
        _way(3, 'motorway', 120, 800, 2000),
      ];
      expect(await drive(ways, 30, sign: 300, asked: [390, 500, 780, 900]), [30, 30, 30, 120]);
      expect(await drive(ways, 80, sign: 300, asked: [390, 500]), [80, 70], reason: 'the exit has a lower one');
    });

    test('a ramp of the route does not end it either', () async {
      final ways = [
        _way(1, 'secondary', 70, -100, 400),
        _way(2, 'motorway_link', 70, 400, 800),
        _way(3, 'motorway', 120, 800, 2000),
      ];
      RouteStep step(String type, double m) => RouteStep(
        name: '',
        distance: 0,
        duration: 0,
        maneuver: Maneuver(type: type, modifier: 'slight right', location: _at(m)),
        alongRoute: m,
      );
      final points = [for (var m = 0.0; m <= 1900; m += 50) _at(m)];
      final route = RouteResult(
        points: points,
        cumulative: cumulativeDistances(points),
        distance: 1900,
        duration: 100,
        steps: [step('depart', 0), step('on ramp', 400), step('merge', 800), step('arrive', 1900)],
        mode: TravelMode.car,
      );
      expect(await drive(ways, 30, sign: 300, asked: [390, 420, 500, 780, 900], route: route), [30, 30, 30, 30, 120]);
      expect(
        (await drive(ways, 30, sign: 300, asked: [390, 500], route: route, seen: false)).last,
        70,
        reason: 'what the driver said ends at the ramp, as before',
      );
    });
  });

  group('the road under the car', () {
    const map = SpeedLimit.kmh(70);
    bool ends(SeenLimit s, List<bool?> slip, {SpeedLimit at = map}) =>
        [for (final on in slip) s.drive(20, slip: on, map: at)].contains(true);

    test('one or two fixes on another road, or none known, say nothing', () {
      final s = SeenLimit()..begin(40);
      expect(ends(s, [true, true, true, true, true, false, false, true, null, null, null, null, true]), isFalse);
      expect(ends(s, [false, false, false]), isTrue);
    });

    test('a sign at the very end of a ramp is one of the road behind it', () {
      final s = SeenLimit()..begin(100);
      expect(ends(s, [true, true, false, false, false, false, false]), isFalse);
      expect(s.holds, isTrue);
    });

    test('without one nothing ends, and a turn is not held back', () {
      final s = SeenLimit();
      expect(ends(s, [true, true, false, false, false, false]), isFalse);
      expect(s.keeps(slip: true, map: map), isFalse);
      s.begin(30);
      expect(s.keeps(slip: true, map: map), isTrue);
      expect(s.keeps(slip: false, map: map), isFalse);
      expect(s.keeps(slip: null, map: map), isFalse);
    });
  });
}
