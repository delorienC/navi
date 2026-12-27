import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/auto_close.dart';
import 'package:navi/logic/back_to_me.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_free.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/map_corner.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/parking_list.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/widgets/status_strips.dart';
import 'package:navi/widgets/user_marker.dart';

import 'support/harness.dart';

final _shots = Platform.environment['NAVI_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(
      Offset.zero & tester.view.physicalSize,
    );
    final b = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

/// The capsule around "© OpenStreetMap".
final _capsule = find.descendant(of: find.byType(OsmAttribution), matching: find.byType(Container));

Finder _end(bool free) => free ? find.byTooltip(FreeDriveTexts.endTooltip) : find.byType(EndButton);

/// Northwards at 50 km/h.
Position _north(int second) => Position(
  latitude: 50 + second * 0.000126,
  longitude: 10,
  timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 14,
  speedAccuracy: 0,
);

/// The buttons for direction and centring while driving.
void main() {
  setUp(() {
    // The real time a picture takes lets the plugins answer that there are none.
    const base = 'dev.fluttercommunity.plus/sensors/';
    for (final name in ['method', 'accelerometer', 'user_accel', 'gyroscope', 'magnetometer', 'barometer']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('$base$name'),
        (_) async => null,
      );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  // The real letters: with those of the tests everything is wider.
  setUpAll(() async {
    final env = Platform.environment, root = env['FLUTTER_ROOT'] ?? '${env['HOME']}/.local/share/flutter';
    final dir = '$root/bin/cache/artifacts/material_fonts';
    for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
      await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
    }
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(412, 915), 1.0),
    (const Size(915, 412), 1.0),
    (const Size(360, 640), 2.0),
  ]) {
    for (final free in [false, true]) {
      final name = '${free ? 'frei' : 'ziel'}_${size.width.toInt()}x${size.height.toInt()}_$scale';
      testWidgets(name, (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await runNavi(tester, size, FakeServers(), (gps, settle) async {
          Future<void> drive(int from, int to) async {
            for (var s = from; s < to; s++) {
              gps.positions.add(_north(s));
              await settle();
            }
          }

          await drive(0, 1);
          if (free) {
            await drive(1, 14);
          } else {
            tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
              const TapPosition(Offset.zero, Offset.zero),
              const LatLng(50.01, 10),
            );
            await settle();
            await tester.tap(find.text('Starten'));
            await settle();
            await drive(1, 5);
          }
          expect(find.byType(MapCorner), findsOneWidget);
          await _shot(tester, '${name}_folgt');
          await tester.dragFrom(tester.getCenter(find.byType(FlutterMap)) + const Offset(40, 0), const Offset(40, 20));
          await settle();
          await _shot(tester, '${name}_verschoben');
          final centre = find.byTooltip('Zentrieren'), direction = find.byTooltip(Texts.mapUpSwitch);
          if (size.height > size.width) {
            final low = tester.getRect(direction), high = tester.getRect(centre);

            expect(low.bottom, tester.getRect(find.byType(Speedometer)).top - 8);
            if (scale > 1 && !free) {
              // A high banner: the menu needs the edge, the two stand left of it.
              final menu = tester.getRect(find.byKey(const ValueKey('map-menu-toggle')));
              expect((high.right, high.bottom), (low.left - 12, low.bottom));
              expect(menu.overlaps(low.expandToInclude(high)), isFalse);
            } else {
              expect(low.right, size.width - 12, reason: 'at the right edge');
              expect((high.right, high.bottom), (low.right, low.top - 12), reason: 'the other above it');
            }
            expect(tester.getRect(find.byType(OsmAttribution)).overlaps(low.expandToInclude(high)), isFalse);
            expect(tester.getRect(find.byType(UserMarker)).overlaps(low.expandToInclude(high)), isFalse);
            await tester.tap(direction);
            await tester.pump();
            await _shot(tester, '${name}_hinweis');
            expect(tester.getRect(find.byTooltip(Texts.mapNorthSwitch)), low, reason: 'it never moves away');
            final said = tester.getRect(find.text(Texts.mapOrientationNorthLabel));
            expect(tester.getRect(find.byType(OsmAttribution)).overlaps(said), isFalse);
            final stop = _end(free);
            expect(tester.getRect(stop).overlaps(said), isFalse);
            expect(
              tester.getSize(find.textContaining('© OpenStreetMap')).height,
              lessThanOrEqualTo(tester.getSize(_capsule).height),
              reason: 'not cut off',
            );
            await tester.pump(MapCorner.showsFor);
          } else {
            // Landscape: above the end button, on its axis.
            final end = tester.getRect(_end(free)), low = tester.getRect(direction), high = tester.getRect(centre);
            expect((low.center.dx, low.bottom), (end.center.dx, end.top - 12));
            expect((high.center.dx, high.bottom), (end.center.dx, low.top - 12));
            await tester.tap(direction);
            await tester.pump();
            await _shot(tester, '${name}_hinweis');
            expect(tester.getRect(find.byTooltip(Texts.mapNorthSwitch)), low, reason: 'it never moves away');
            expect(tester.getRect(find.text(Texts.mapOrientationNorthLabel)).right, lessThan(low.left));
            await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await _shot(tester, '${name}_menue');
            expect(centre.hitTestable(), findsNothing, reason: 'the open menu takes their place');
            await tester.pump(MapCorner.showsFor);
          }
        });
      });
    }
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('the car parks are offered at the left, the buttons stay (letters x$scale)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final servers = FakeServers()..autobahn['A8/closure'] = closureAnswer();
      await runNavi(tester, const Size(412, 915), servers, (gps, settle) async {
        gps.positions.add(_north(0));
        await settle();
        tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
          const TapPosition(Offset.zero, Offset.zero),
          const LatLng(50.01, 10),
        );
        await settle();
        await tester.tap(find.text('Starten'));
        await settle();
        gps.positions.add(_north(2));
        await settle();
        final direction = find.byTooltip(Texts.mapUpSwitch), before = tester.getRect(direction);
        for (var s = 3; s < 30; s++) {
          gps.positions.add(_north(s));
          await settle();
        }
        final park = tester.getRect(find.byType(ParkButton));
        await _shot(tester, 'parken_$scale');
        expect((park.left, park.bottom), (12, before.bottom));
        expect(tester.getRect(direction), before);
      });
    });
  }

  // A closure ahead (strip at the top right), the car parks, letters and a notch.
  for (final (size, scale) in [
    (const Size(915, 412), 1.0),
    (const Size(915, 412), 2.0),
    (const Size(568, 320), 1.0),
    (const Size(568, 320), 2.0),
    (const Size(760, 360), 1.0),
    (const Size(760, 360), 2.0),
  ]) {
    testWidgets('landscape: nothing covers another at the right edge, $size x$scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.padding = const FakeViewPadding(right: 40);
      addTearDown(tester.view.resetPadding);
      final servers = FakeServers()..autobahn['A8/closure'] = closureAnswer();
      await runNavi(tester, size, servers, (gps, settle) async {
        gps.positions.add(_north(0));
        await settle();
        tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
          const TapPosition(Offset.zero, Offset.zero),
          const LatLng(50.01, 10),
        );
        await settle();
        await tester.tap(find.text('Starten').hitTestable());
        await settle();
        final name = 'quer_${size.width.toInt()}_$scale';
        void apart(String when) {
          final all = {
            'end': find.byType(EndButton),
            'direction': find.byTooltip(Texts.mapUpSwitch),
            'centre': find.byTooltip('Zentrieren'),
            'menu': find.byKey(const ValueKey('map-menu-toggle')),
            'notice': _capsule,
            if (find.byType(ParkButton).evaluate().isNotEmpty) 'park': find.byType(ParkButton),
            if (find.byType(StatusStrips).evaluate().isNotEmpty) 'strips': find.byType(StatusStrips),
          }.map((k, f) => MapEntry(k, tester.getRect(f)));
          for (final a in all.entries) {
            for (final b in all.entries) {
              if (a.key == b.key) continue;
              expect(a.value.overlaps(b.value), isFalse, reason: '$when: ${a.key} ${a.value} on ${b.key} ${b.value}');
            }
            expect(a.value.right, lessThanOrEqualTo(size.width - 40), reason: '${a.key} in the notch');
          }
        }

        for (var s = 2; s < 30; s++) {
          gps.positions.add(_north(s));
          await settle();
          if (s != 4 && s != 29) continue;
          await tester.dragFrom(
            tester.getCenter(find.byType(FlutterMap)) + const Offset(60, -20),
            const Offset(20, 20),
          );
          await settle();
          await _shot(tester, '${name}_$s');
          apart('second $s');
        }
        final park = tester.getRect(find.byType(ParkButton)), end = tester.getRect(find.byType(EndButton));
        expect((park.right, park.bottom), (end.left - 12, end.bottom - (size.width > 800 ? 0 : 16)));
      });
    });
  }

  for (final (inset, narrow, above) in [(100.0, false, true), (170.0, true, true), (230.0, true, false)]) {
    testWidgets('landscape: things at the top down to $inset dp', (tester) async {
      final menu = AutoClose();
      addTearDown(menu.dispose);
      bool? told;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 340,
              child: CornerAboveEnd(
                menu: menu,
                corner: ({bool narrow = false, bool noticeBeside = false}) {
                  told = narrow;
                  return const SizedBox(key: ValueKey('buttons'), width: 48, height: 48);
                },
                topInset: inset,
                mapWidth: 400,
                right: 12,
                bottom: 16,
                park: const SizedBox(key: ValueKey('park'), width: 56, height: 56),
              ),
            ),
          ),
        ),
      );
      expect(told, narrow);
      final box = tester.getRect(find.byType(CornerAboveEnd));
      final buttons = tester.getRect(find.byKey(const ValueKey('buttons'))).shift(-box.topLeft);
      final park = tester.getRect(find.byKey(const ValueKey('park'))).shift(-box.topLeft);
      expect(buttons.top, greaterThanOrEqualTo(inset), reason: 'never under them');
      expect(buttons.overlaps(park), isFalse);
      expect(buttons.bottom, above ? 340 - 16 - 56 - 12 : 340 - 16);
    });
  }

  group('back to the car by itself', () {
    late bool driving, following, busy;
    late int came;
    late BackToMe back;
    setUp(() {
      driving = true;
      following = busy = false;
      came = 0;
      back = BackToMe(
        driving: () => driving,
        following: () => following,
        busy: () => busy,
        onBack: () {
          came++;
          following = true;
        },
      );
    });

    testWidgets('eight seconds after the last touch', (tester) async {
      back.left();
      await tester.pump(const Duration(seconds: 7));
      back.left();
      await tester.pump(const Duration(seconds: 7));
      expect(came, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(came, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(came, 1);
    });

    testWidgets('not while a finger lies on the map or something is open', (tester) async {
      back.left();
      back.fingerDown();
      await tester.pump(const Duration(seconds: 20));
      back.fingerUp();
      busy = true;
      await tester.pump(const Duration(seconds: 20));
      busy = false;
      await tester.pump(const Duration(seconds: 7));
      expect(came, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(came, 1);
    });

    testWidgets('after the overview thirty seconds, also if it is touched; then eight again', (tester) async {
      back.left(overview: true);
      await tester.pump(const Duration(seconds: 20));
      back.left();
      await tester.pump(const Duration(seconds: 29));
      expect(came, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(came, 1);
      back.left();
      following = false;
      await tester.pump(const Duration(seconds: 8));
      expect(came, 2);
    });

    testWidgets('never while planning', (tester) async {
      driving = false;
      back.left();
      await tester.pump(const Duration(minutes: 1));
      driving = true;
      back.left();
      driving = false;
      await tester.pump(const Duration(minutes: 1));
      expect(came, 0);
    });
  });

  testWidgets('a zoomed map goes back softly to the car and its zoom', (tester) async {
    await runNavi(tester, const Size(360, 640), FakeServers(), (gps, settle) async {
      for (var s = 0; s < 14; s++) {
        gps.positions.add(_north(s));
        await settle();
      }
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;
      final zoom = map.camera.zoom;
      final middle = tester.getCenter(find.byType(FlutterMap));
      final a = await tester.startGesture(middle - const Offset(20, 0)),
          b = await tester.startGesture(middle + const Offset(20, 0));
      for (var i = 0; i < 5; i++) {
        await a.moveBy(const Offset(-12, 0));
        await b.moveBy(const Offset(12, 0));
      }
      await a.up();
      await b.up();
      await tester.pump();
      final near = map.camera.zoom;
      expect(near, greaterThan(zoom + 0.5));
      final seen = <double>{};
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        seen.add(map.camera.zoom);
      }
      expect(map.camera.zoom, closeTo(zoom, 0.01));
      expect(seen.where((z) => z > zoom + 0.02 && z < near - 0.02), isNotEmpty, reason: 'no jump');
      expect(find.byTooltip('Zentrieren'), findsNothing);
    });
  });
}
