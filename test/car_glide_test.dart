import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/car_glide.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/widgets/user_marker.dart';

import 'support/harness.dart';

const _metre = 1 / 111195.0;

/// Northwards at 14 m/s.
Position _north(int s) => Position(
  latitude: 50 + s * 14 * _metre,
  longitude: 10,
  timestamp: DateTime(2026, 12, 24, 10).add(Duration(seconds: s)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 14,
  speedAccuracy: 0,
);
Duration _ms(int v) => Duration(milliseconds: v);

void main() {
  test('between two fixes the car moves evenly, without a step at the fix', () {
    final g = CarGlide();
    final places = <double>[];
    for (var ms = 0; ms < 8000; ms += 50) {
      if (ms % 1000 == 0) {
        // Every other fix is 3 m off, as the GPS is.
        final m = ms / 1000 * 14 + (ms % 2000 == 0 ? 3 : 0);
        g.fix(_ms(ms), LatLng(50 + m * _metre, 10), bearing: 0, speed: 14, zoom: 16);
      }
      places.add((g.pose(_ms(ms))!.at.latitude - 50) / _metre);
    }
    for (var i = 1; i < places.length; i++) {
      expect(places[i] - places[i - 1], inInclusiveRange(0.0, 1.5), reason: 'step $i; at 14 m/s 0.7 m are even');
    }
  });

  test('on a route it follows the bend, and it turns the short way round', () {
    final points = [const LatLng(50, 10), const LatLng(50 + 100 * _metre, 10), const LatLng(50 + 100 * _metre, 10.01)];
    final route = RouteResult(
      points: points,
      steps: const [],
      distance: 0,
      duration: 0,
      mode: TravelMode.car,
      cumulative: cumulativeDistances(points),
    );
    final g = CarGlide()
      ..fix(Duration.zero, LatLng(50 + 95 * _metre, 10), bearing: 350, speed: 20, zoom: 16, route: route, along: 95);
    final p = g.pose(_ms(1000))!;
    expect((p.at.latitude - 50) / _metre, closeTo(100, 0.5));
    expect(p.at.longitude, greaterThan(10.0001));
    g.fix(_ms(1000), p.at, bearing: 10, speed: 20, zoom: 16);
    final b = g.pose(_ms(1100))!.bearing;
    expect(b > 350 || b < 10, isTrue, reason: '$b');
  });

  test('without fixes it stops soon, a jump is not glided', () {
    final g = CarGlide()..fix(Duration.zero, const LatLng(50, 10), bearing: 0, speed: 10, zoom: 16);
    expect((g.pose(const Duration(seconds: 20))!.at.latitude - 50) / _metre, closeTo(10 * CarGlide.carry, 0.1));
    expect(g.still(const Duration(seconds: 3)), isTrue);
    g.fix(const Duration(seconds: 20), const LatLng(51, 10), bearing: 0, speed: 0, zoom: 16);
    expect(g.pose(const Duration(seconds: 20))!.at.latitude, 51);
    expect(g.still(_ms(20001)), isTrue);
  });

  testWidgets('in the app the map moves on between two fixes, with the arrow in its place', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      for (var s = 0; s < 14; s++) {
        gps.positions.add(_north(s));
        await settle();
      }
      MapCamera camera() => tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;
      final arrow = tester.getCenter(find.byType(UserMarker));
      gps.positions.add(_north(14));
      await tester.pump(_ms(40));
      final seen = <double>[];
      for (var i = 0; i < 10; i++) {
        await tester.pump(_ms(80));
        seen.add(camera().center.latitude);
      }
      expect(seen.toSet().length, greaterThanOrEqualTo(9), reason: 'a new picture nearly each time');
      expect(seen.last - seen.first, closeTo(14 * 0.72 * _metre, 4 * _metre));
      expect((tester.getCenter(find.byType(UserMarker)) - arrow).distance, lessThan(1.5));
    });
  });
}
