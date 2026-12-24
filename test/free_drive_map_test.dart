import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/models.dart';
import 'package:navi/services/map_tiles.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_offline.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/map_corner.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/widgets/user_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

/// Eastwards at 50 km/h.
Position _east(int second) => Position(
      latitude: 50,
      longitude: 10 + second * 0.0002,
      timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 90,
      headingAccuracy: 0,
      speed: 14,
      speedAccuracy: 0,
    );

Future<void> _drive(FakeGeolocator gps, Future<void> Function() settle, {int from = 0, int to = 30}) async {
  for (var s = from; s < to; s++) {
    gps.positions.add(_east(s));
    await settle();
  }
}

void main() {
  MapCamera camera(WidgetTester t) => t.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;
  double up(WidgetTester t) => (-camera(t).rotation) % 360;

  for (final size in [const Size(360, 760), const Size(760, 360)]) {
    final wide = size.width > size.height;
    testWidgets('free drive $size: the direction of travel is up, the arrow stands low in the free part',
        (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(gps, settle);
        expect(find.byType(FreeDriveOverlay), findsOneWidget);
        expect(up(tester), closeTo(90, 0.5));
        final left = wide ? bannerColumnWidth(size.width) : 0.0;
        final arrow = tester.getCenter(find.byType(UserMarker));
        expect(arrow.dx, closeTo(left + (size.width - left) / 2, 1), reason: 'the middle of what is seen of the map');
        expect(arrow.dy, greaterThan(wide ? size.height * 0.6 : 300));
        if (!wide) expect(arrow.dy, lessThan(tester.getTopLeft(find.byType(Speedometer)).dy - 40));
        expect(camera(tester).zoom, closeTo(navZoom(mode: TravelMode.car, kmh: 50.4, choice: MapZoom.normal), 0.01));
      });
    });

    testWidgets('free drive $size: one tap puts north up and back, it is said and kept', (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(gps, settle, to: 14);
        await tester.tap(find.byTooltip(Texts.mapUpSwitch));
        await tester.pump();
        expect(up(tester), closeTo(0, 0.01));
        expect(find.text(Texts.mapOrientationNorthLabel), findsOneWidget);
        await tester.pump(MapCorner.showsFor);
        await tester.pump();
        expect(find.text(Texts.mapOrientationNorthLabel), findsNothing);
        final p = await SharedPreferences.getInstance();
        expect(p.getKeys().map(p.get).join(), contains('"orientation":"north"'));
        await _drive(gps, settle, from: 14, to: 16);
        expect(up(tester), closeTo(0, 0.01), reason: 'stays while driving on');
        await tester.tap(find.byTooltip(Texts.mapNorthSwitch));
        await tester.pump();
        expect(up(tester), closeTo(90, 0.5));
        await tester.pump(MapCorner.showsFor);
      });
    });

    testWidgets('free drive $size: a map moved and zoomed by hand comes back with "Zentrieren"', (tester) async {
      final centre = wide ? find.byTooltip('Zentrieren') : find.text('Zentrieren');
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(gps, settle);
        expect(centre, findsNothing);
        final middle = tester.getCenter(find.byType(FlutterMap));
        await tester.dragFrom(middle, const Offset(60, 20));
        await settle();
        tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.move(const LatLng(50.1, 10.1), 19);
        await _drive(gps, settle, from: 30, to: 32);
        expect(camera(tester).zoom, 19);
        await tester.tap(centre);
        await settle();
        expect(centre, findsNothing);
        expect(camera(tester).zoom, lessThan(18));
        expect(camera(tester).center.latitude, closeTo(50, 0.01));
      });
    });
  }

  testWidgets('the direction button also turns a map that was moved by hand', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _drive(gps, settle, to: 14);
      await tester.dragFrom(tester.getCenter(find.byType(FlutterMap)), const Offset(60, 20));
      await settle();
      expect(find.text('Zentrieren'), findsOneWidget);
      await tester.tap(find.byTooltip(Texts.mapUpSwitch));
      await tester.pump(MapCorner.showsFor);
      await tester.pump();
      expect(up(tester), closeTo(0, 0.01));
      expect(find.text('Zentrieren'), findsNothing);
    });
  });

  testWidgets('after the free drive north is up again', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _drive(gps, settle, to: 14);
      expect(up(tester), closeTo(90, 0.5));
      await tester.tap(find.byTooltip('Freie Fahrt beenden'));
      await _drive(gps, settle, from: 14, to: 16);
      expect(up(tester), closeTo(0, 0.01));
    });
  });

  testWidgets('a dead spot is told while the map is coarse', (tester) async {
    addTearDown(() => MapTiles.missing.value = false);
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _drive(gps, settle, to: 14);
      expect(find.text(OfflineTexts.mapCoarse), findsNothing);
      MapTiles.missing.value = true;
      await settle();
      expect(find.text(OfflineTexts.mapCoarse), findsOneWidget);
      MapTiles.missing.value = false;
      await settle();
      expect(find.text(OfflineTexts.mapCoarse), findsNothing);
    });
  });
}
