import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/models.dart';
import 'package:navi/widgets/end_slider.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/speed_widgets.dart';

import 'support/harness.dart';

const _portrait = Size(412, 915);
const _landscape = Size(915, 412);

/// A closure on the route in the shape of the Autobahn API (the real answers
/// in the fixtures hold no closure near the test route).
Map<String, Object> _closure() => {
      'closure': [
        {
          'identifier': 'TEST_CLOSURE_1',
          'isBlocked': 'true',
          'future': false,
          'title': 'A8 | Teststrecke',
          'subtitle': ' Nord -> Süd',
          'startTimestamp': '2026-12-21T06:54:00+01:00',
          'coordinate': {'lat': 50.004, 'long': 10.0},
          'description': ['Vollsperrung'],
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [10.0, 50.003],
              [10.0, 50.004],
              [10.0, 50.006],
              [10.0, 50.007],
            ]
          },
        }
      ]
    };

Future<void> _chooseDestination(WidgetTester tester, Future<void> Function() settle,
    FakeGeolocator gps) async {
  gps.positions.add(fix(50, 10));
  await settle();
  tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
      const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
  await settle();
}

Rect _rect(WidgetTester tester, Finder f) => tester.getRect(f.first);

void main() {
  for (final (name, size) in [('portrait', _portrait), ('landscape', _landscape)]) {
    testWidgets('the OpenStreetMap notice stays visible and uncovered ($name)', (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        final notice = find.text('© OpenStreetMap');
        void expectFree(List<Finder> others) {
          final n = tester.getRect(notice);
          expect(n.left, greaterThanOrEqualTo(0));
          expect(n.bottom, lessThanOrEqualTo(size.height));
          for (final f in others) {
            for (final e in f.evaluate()) {
              final r = tester.getRect(find.byElementPredicate((x) => x == e));
              expect(n.overlaps(r), isFalse, reason: '$f covers the notice');
            }
          }
        }

        expectFree([find.byTooltip('Mein Standort')]);
        await _chooseDestination(tester, settle, gps);
        expectFree([find.text('Starten'), find.byTooltip('Mein Standort'), find.text('Auto')]);
        await tester.tap(find.text('Starten'));
        await settle();
        expectFree([find.byType(EndSlider), find.byType(SpeedBox), find.byTooltip('Ton aus')]);
        await slideToEnd(tester, settle);
      });
    });
  }

  testWidgets('in landscape the banner has its own column of at most 36 percent', (tester) async {
    await runNavi(tester, _landscape, FakeServers(), (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      await tester.tap(find.text('Starten'));
      await settle();
      final banner = _rect(tester, find.byType(ManeuverBanner));
      expect(banner.width, lessThanOrEqualTo(_landscape.width * 0.36));
      expect(banner.height, lessThan(_landscape.height * 0.4));
      final buttons = _rect(tester, find.byTooltip('Ton aus'));
      expect(banner.overlaps(buttons), isFalse);
      expect(_rect(tester, find.byType(SpeedBox)).left, greaterThan(banner.right));
      await slideToEnd(tester, settle);
    });
  });

  testWidgets('in landscape with a warning the end slider stays fully on screen', (tester) async {
    final servers = FakeServers()..autobahn['A8/closure'] = _closure();
    await runNavi(tester, _landscape, servers, (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      await tester.ensureVisible(find.text('Starten'));
      await tester.tap(find.text('Starten'));
      await settle();
      expect(find.text('Sperrung auf deiner Route'), findsOneWidget);
      final slider = _rect(tester, find.byType(EndSlider));
      expect(slider.bottom, lessThanOrEqualTo(_landscape.height));
      expect(slider.height, greaterThanOrEqualTo(48));
      await slideToEnd(tester, settle);
    });
  });

  testWidgets('the legend explains the pink roads and the symbols', (tester) async {
    await runNavi(tester, _portrait, FakeServers(), (gps, settle) async {
      await tester.tap(find.byTooltip('Legende'));
      await settle();
      expect(find.text('Rosa Straßen sind Autobahnen, kein Stau.'), findsOneWidget);
      expect(find.text('Deine Route'), findsOneWidget);
      expect(find.text('Sperrung'), findsOneWidget);
      expect(find.textContaining('nur für Autobahnen'), findsOneWidget);
      await tester.tap(find.text('Schließen'));
      await settle();
      expect(find.text('Deine Route'), findsNothing);
    });
  });

  testWidgets('the legend is not offered while navigating', (tester) async {
    await runNavi(tester, _portrait, FakeServers(), (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      await tester.tap(find.text('Starten'));
      await settle();
      expect(find.byTooltip('Legende'), findsNothing);
      await slideToEnd(tester, settle);
    });
  });

  testWidgets('clearing the history asks first and keeps home and work', (tester) async {
    await runNavi(tester, _portrait, FakeServers(), (gps, settle) async {
      gps.positions.add(fix(50, 10));
      await settle();
      await tester.enterText(find.byType(TextField), 'Test');
      await settle();
      await tester.tap(find.text('Testort'));
      await settle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await settle();
      await tester.tap(find.text('Als Zuhause speichern'));
      await settle();
      await tester.tap(find.byTooltip('Löschen'));
      await settle();
      await tester.tap(find.byType(TextField));
      await settle();
      await tester.tap(find.text('Verlauf löschen'));
      await settle();
      expect(find.text('Verlauf löschen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle();
      expect(find.text('Verlauf löschen'), findsOneWidget);
      await tester.tap(find.text('Verlauf löschen'));
      await settle();
      await tester.tap(find.text('Löschen'));
      await settle();
      expect(find.text('Verlauf gelöscht'), findsOneWidget);
      expect(find.text('Verlauf löschen'), findsNothing);
      expect(find.text('Zuhause'), findsOneWidget);
      expect(find.byIcon(Icons.history), findsNothing);
    });
  });

  testWidgets('a closure on the route is warned about before and during the drive', (tester) async {
    final servers = FakeServers()..autobahn['A8/closure'] = _closure();
    await runNavi(tester, _portrait, servers, (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      expect(find.text('Sperrung auf deiner Route'), findsOneWidget);
      expect(find.textContaining('A8, '), findsOneWidget);
      await tester.tap(find.text('Starten'));
      await settle();
      expect(find.text('Sperrung auf deiner Route'), findsOneWidget);
      await tester.tap(find.byTooltip('Schließen'));
      await settle();
      expect(find.text('Sperrung auf deiner Route'), findsNothing);
      await slideToEnd(tester, settle);
    });
  });

  testWidgets('without any report there is no warning', (tester) async {
    await runNavi(tester, _portrait, FakeServers(), (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      expect(find.text('Sperrung auf deiner Route'), findsNothing);
    });
  });

  testWidgets('choosing a suggestion closes the keyboard', (tester) async {
    await runNavi(tester, _portrait, FakeServers(), (gps, settle) async {
      gps.positions.add(fix(50, 10));
      await settle();
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Testort');
      await settle();
      await tester.tap(find.text('Testort').last);
      await settle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isFalse);
    });
  });

  testWidgets('a failing suggestion service says so and offers the search key', (tester) async {
    final servers = FakeServers()..photonDown = true;
    await runNavi(tester, _portrait, servers, (gps, settle) async {
      await tester.enterText(find.byType(TextField), 'Test');
      await settle();
      expect(find.textContaining('Suchen'), findsOneWidget);
    });
  });

  group('own speed and the limit', () {
    testWidgets('the own speed is a dark box, over the limit it is amber', (tester) async {
      Future<Material> pump(bool over) async {
        await tester.pumpWidget(MaterialApp(home: Center(child: SpeedBox(speed: 20, over: over))));
        return tester.widget<Material>(find.descendant(
            of: find.byType(SpeedBox), matching: find.byType(Material)).first);
      }

      final calm = await pump(false);
      expect(calm.color, ink);
      expect(calm.shape, isNull);
      expect(calm.borderRadius, isNotNull);
      final fast = await pump(true);
      expect(fast.color, warnAmber);
      expect(find.text('72'), findsOneWidget);
    });

    testWidgets('the sign is round with the limit as the only text', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Center(child: SpeedLimitSign(kmh: 50))));
      expect(find.text('50'), findsOneWidget);
      expect(find.textContaining('km/h'), findsNothing);
      final material = tester.widget<Material>(
          find.descendant(of: find.byType(SpeedLimitSign), matching: find.byType(Material)).first);
      expect(material.shape, isA<CircleBorder>());
    });

    testWidgets('no sign without a limit, the box stays', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Center(child: SpeedColumn(speed: 10, limit: null, over: false))));
      expect(find.byType(SpeedLimitSign), findsNothing);
      expect(find.byType(SpeedBox), findsOneWidget);
    });
  });

  group('banner', () {
    NavState state({bool offRoute = false}) => NavState(
          nextStep: RouteStep(
              maneuver: Maneuver(type: 'turn', modifier: 'left', location: const LatLng(50, 10)),
              name: 'Ringstraße',
              distance: 100,
              duration: 10,
              alongRoute: 100),
          stepAfter: null,
          distanceToNext: 100,
          remainingDistance: 500,
          remainingDuration: 60,
          snappedPosition: const LatLng(50, 10),
          routeBearing: 0,
          offRoute: offRoute,
          arrived: false,
        );

    Future<void> pumpBanner(WidgetTester tester, NavState nav,
        {bool rerouting = false, bool offline = false, bool gpsLost = false}) {
      return tester.pumpWidget(MaterialApp(
        home: ManeuverBanner(
            nav: nav,
            mode: TravelMode.car,
            rerouting: rerouting,
            gpsLost: gpsLost,
            offline: offline,
            destinationName: 'Ziel'),
      ));
    }

    testWidgets('off the route and offline the banner does not claim to calculate', (tester) async {
      await pumpBanner(tester, state(offRoute: true), offline: true);
      expect(find.textContaining('neu berechnet'), findsNothing);
      await pumpBanner(tester, state(offRoute: true));
      expect(find.textContaining('neu berechnet'), findsOneWidget);
    });

    testWidgets('without GPS the old instruction is dimmed', (tester) async {
      await pumpBanner(tester, state(), gpsLost: true);
      expect(tester.widget<Opacity>(find.byType(Opacity).first).opacity, 0.6);
    });
  });
}
