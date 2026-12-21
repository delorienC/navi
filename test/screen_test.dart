import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/models.dart';
import 'package:navi/widgets/drive_hint_badge.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/led_blink.dart';
import 'package:navi/widgets/led_digits.dart';

import 'support/harness.dart';

const _portrait = Size(412, 915);
const _landscape = Size(915, 412);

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
        expectFree([find.byType(EndButton), find.byType(Speedometer), find.byType(MapLimitSign)]);
        await endNavigation(tester, settle);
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
      final menu = _rect(tester, find.byKey(const ValueKey('map-menu-toggle')));
      expect(banner.overlaps(menu), isFalse);
      expect(_rect(tester, find.byType(Speedometer)).right, lessThanOrEqualTo(banner.right + 1));
      await endNavigation(tester, settle);
    });
  });

  testWidgets('in landscape with a warning the end button stays fully on screen', (tester) async {
    final servers = FakeServers()..autobahn['A8/closure'] = closureAnswer();
    await runNavi(tester, _landscape, servers, (gps, settle) async {
      await _chooseDestination(tester, settle, gps);
      await tester.ensureVisible(find.text('Starten'));
      await tester.tap(find.text('Starten'));
      await settle();
      expect(find.text('Sperrung auf deiner Route'), findsOneWidget);
      final end = _rect(tester, find.byType(EndButton));
      expect(end.bottom, lessThanOrEqualTo(_landscape.height));
      expect(end.height, greaterThanOrEqualTo(48));
      await endNavigation(tester, settle);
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
      await tester.ensureVisible(find.text('Schließen'));
      await settle();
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
      await endNavigation(tester, settle);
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
    final servers = FakeServers()..autobahn['A8/closure'] = closureAnswer();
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
      await endNavigation(tester, settle);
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
    Widget app(Widget child) => MaterialApp(home: Center(child: child));

    testWidgets('the speedometer is an LED display, never a sign', (tester) async {
      await tester.pumpWidget(app(const Speedometer(speed: 20, limit: 80, over: false)));
      expect(find.byType(SpeedLimitSign), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Dein Tempo: 72')), findsOneWidget);
    });

    testWidgets('the display shows only the own speed, the limit stays on the map', (tester) async {
      for (final portrait in [false, true]) {
        await tester.pumpWidget(app(Speedometer(speed: 20, limit: 80, over: false, portrait: portrait)));
        // Only the speed lights up; the fine places are dark shading.
        expect(
            find.descendant(
                of: find.byType(Speedometer),
                matching: find.byWidgetPredicate((w) => w is LedNumber && w.chars.any((c) => c != ' '))),
            findsOneWidget);
        expect(find.text('LIMIT'), findsNothing);
      }
      await tester.pumpWidget(app(const Speedometer(speed: 20, limit: 80, over: false, gap: 70)));
      expect(find.text('80'), findsNothing);
    });

    testWidgets('over the limit the digits blink and the lamp says so, below it stays still',
        (tester) async {
      Future<bool> blinks(bool over) async {
        await tester.pumpWidget(app(Speedometer(speed: over ? 20 : 10, limit: 50, over: over)));
        return find
            .descendant(of: find.byType(Speedometer), matching: find.byType(LedBlink))
            .evaluate()
            .map((e) => (e.widget as LedBlink).active)
            .contains(true);
      }

      expect(await blinks(false), isFalse);
      expect(await blinks(true), isTrue);
      expect(find.bySemanticsLabel(RegExp('Zu schnell')), findsOneWidget);
    });

    test('a speed has three characters, leading zeros stay dark', () {
      expect(LedMath.speedChars(5), [' ', ' ', '5']);
      expect(LedMath.speedChars(0), [' ', ' ', '0']);
      expect(LedMath.speedChars(72), [' ', '7', '2']);
      expect(LedMath.speedChars(130), ['1', '3', '0']);
      expect(LedMath.speedChars(1500), ['9', '9', '9']);
    });

    test('each digit lights the right segments', () {
      const expected = {
        '0': 'abcdef', '1': 'bc', '2': 'abdeg', '3': 'abcdg', '4': 'bcfg',
        '5': 'acdfg', '6': 'acdefg', '7': 'abc', '8': 'abcdefg', '9': 'abcdfg',
        '-': 'g', ' ': '',
      };
      expected.forEach((char, segments) => expect(LedMath.segments(char), segments));
    });

    test('colour: amber, red-orange from +1, red above +10 km/h or +15 percent', () {
      expect(LedMath.level(50, null), OverLevel.none);
      expect(LedMath.level(50.5, 50), OverLevel.none);
      expect(LedMath.level(51, 50), OverLevel.warn);
      expect(LedMath.level(60, 50), OverLevel.warn);
      expect(LedMath.level(60.5, 50), OverLevel.critical);
      expect(LedMath.level(135, 120), OverLevel.warn);
      expect(LedMath.level(138.5, 120), OverLevel.critical);
      expect(LedMath.color(OverLevel.none), LedMath.amber);
      expect(LedMath.color(OverLevel.warn), LedMath.orange);
      expect(LedMath.color(OverLevel.critical), LedMath.red);
    });

    test('the blink is on for 0.6 s and never fully off', () {
      expect(LedMath.blinkAlpha(0), 1);
      expect(LedMath.blinkAlpha(0.59), 1);
      expect(LedMath.blinkAlpha(0.6), LedMath.blinkLow);
      expect(LedMath.blinkLow, greaterThanOrEqualTo(0.35));
    });

    testWidgets('the display paints without errors, compact and full, light and dark',
        (tester) async {
      for (final dark in [false, true]) {
        for (final compact in [false, true]) {
          await tester.pumpWidget(MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Center(child: Speedometer(speed: 20, limit: 80, over: false, gap: compact ? 70 : 200)),
          ));
          await tester.pumpAndSettle();
          expect(find.byType(CustomPaint), findsWidgets);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('curve and hazard have their lamps and do not take taps', (tester) async {
      await tester.pumpWidget(app(const Speedometer(
          speed: 10, limit: null, over: false, hint: DriveHint.curve)));
      expect(find.bySemanticsLabel(Texts.curveHintLabel), findsOneWidget);
      await tester.pumpWidget(app(const Speedometer(
          speed: 10, limit: null, over: false, hint: DriveHint.brake)));
      expect(find.bySemanticsLabel(Texts.brakeHintLabel), findsOneWidget);
      final ignore = find.ancestor(of: find.byType(Speedometer), matching: find.byType(IgnorePointer));
      expect(ignore, findsWidgets);
    });

    testWidgets('the warning lamps are large enough to read at a glance', (tester) async {
      double lamp(Speedometer s) {
        return find
            .descendant(of: find.byType(Speedometer), matching: find.byType(Icon))
            .evaluate()
            .map((e) => tester.getSize(find.byWidget(e.widget)).width)
            .reduce((a, b) => a < b ? a : b);
      }

      const landscape = Speedometer(speed: 20, limit: 80, over: false, width: 263, gap: 160);
      await tester.pumpWidget(app(landscape));
      expect(lamp(landscape), greaterThanOrEqualTo(26));
      const portrait = Speedometer(speed: 20, limit: 80, over: false, width: 360, portrait: true);
      await tester.pumpWidget(app(portrait));
      expect(lamp(portrait), greaterThanOrEqualTo(20));
    });

    testWidgets('the compact form (gap under 76 dp) is a small housing with dots and no unit line', (tester) async {
      await tester.pumpWidget(app(const Speedometer(speed: 10, limit: 50, over: false, gap: 70)));
      expect(find.text('KM/H'), findsNothing);
      expect(find.text('50'), findsNothing);
      expect(tester.getSize(find.byType(Speedometer)).height, 66);
      expect(tester.getSize(find.byType(Speedometer)).width, closeTo(172, 1));
    });

    testWidgets('the sign is round with the limit as the only text', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Center(child: SpeedLimitSign(kmh: 50))));
      expect(find.text('50'), findsOneWidget);
      expect(find.textContaining('km/h'), findsNothing);
      final material = tester.widget<Material>(
          find.descendant(of: find.byType(SpeedLimitSign), matching: find.byType(Material)).first);
      expect(material.shape, isA<CircleBorder>());
    });

    testWidgets('no sign on the map without a limit', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Center(child: MapLimitSign(limit: null))));
      expect(find.byType(SpeedLimitSign), findsNothing);
    });

    testWidgets('a blinking own limit on the map can be tapped to keep it', (tester) async {
      var kept = 0;
      await tester.pumpWidget(MaterialApp(
          home: Center(
              child: MapLimitSign(
                  limit: 30,
                  blinking: true,
                  keepLabel: 'Tempolimit 30, prüfen.',
                  onKeep: () => kept++))));
      expect(tester.widget<SpeedLimitSign>(find.byType(SpeedLimitSign)).blinking, isTrue);
      expect(find.bySemanticsLabel('Tempolimit 30, prüfen.'), findsOneWidget);
      await tester.tap(find.byType(SpeedLimitSign));
      expect(kept, 1);
      expect(tester.getSize(find.byType(SpeedLimitSign)).width, 64);
    });

    testWidgets('a sign that does not blink does nothing on a tap', (tester) async {
      var kept = 0;
      await tester.pumpWidget(MaterialApp(
          home: Center(
              child: MapLimitSign(limit: 30, onKeep: () => kept++))));
      await tester.tap(find.byType(SpeedLimitSign));
      expect(kept, 0);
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
