import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/texts.dart';
import 'package:navi/texts_sound.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/navigation_panels.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/harness.dart';

Future<void> _drive(WidgetTester tester, FakeGeolocator gps, Future<void> Function() settle) async {
  gps.positions.add(fix(50, 10));
  await settle();
  tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
      const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
  await settle();
  await tester.tap(find.text('Starten'));
  await settle();
}

void main() {
  for (final size in [const Size(360, 640), const Size(412, 915)]) {
    testWidgets('portrait $size: menu top right, end top left, tacho and bar bottom left',
        (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(tester, gps, settle);
        final screen = Offset.zero & size;
        final banner = tester.getRect(find.byType(ManeuverBanner));
        final menu = tester.getRect(find.byKey(const ValueKey('map-menu-toggle')));
        final tacho = tester.getRect(find.byType(Speedometer));
        final bar = tester.getRect(find.byType(DriveActionBar));
        final end = tester.getRect(find.byType(EndButton));

        expect(menu.size, const Size(56, 56));
        expect(menu.right, size.width - 12);
        expect(menu.top, greaterThanOrEqualTo(banner.bottom));
        expect(bar.height, actionBarHeight(false, size.height));
        expect(bar.height, size.height < 700 ? 56 : 64);
        expect(end.size, const Size(48, 48));
        expect(screen.contains(end.bottomRight), isTrue);
        expect(end.top, menu.top, reason: 'the end button is next to the menu button');
        expect(end.left, 12);
        expect(end.bottom, lessThan(tacho.top));
        expect(tacho.bottom, lessThanOrEqualTo(bar.top));
        expect(tacho.left, lessThan(size.width / 4));
        expect(tacho.top, greaterThan(menu.bottom));

        // The menu opens downwards and never covers the banner.
        await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
        await settle();
        for (final entry in [SoundTexts.menuTitle, 'Übersicht', Texts.menuHeadUp]) {
          final r = tester.getRect(find.text(entry));
          expect(r.top, greaterThan(menu.bottom));
          expect(r.overlaps(banner), isFalse);
          expect(r.right, lessThan(menu.left), reason: 'the texts stand left of the buttons');
          expect(r.left, greaterThanOrEqualTo(0));
        }
        await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
        await settle();
        expect(find.text(SoundTexts.menuTitle), findsNothing);
        await endNavigation(tester, settle);
      });
    });
  }

  testWidgets('only the end button asks to end, no tap at the menu does', (tester) async {
    await runNavi(tester, const Size(360, 640), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      final menu = tester.getCenter(find.byKey(const ValueKey('map-menu-toggle')));
      for (final spot in [menu, menu, menu + const Offset(-26, 0), menu + const Offset(-26, 0)]) {
        await tester.tapAt(spot);
        await settle();
        expect(find.text('Ja, beenden'), findsNothing);
      }
      await tester.tap(find.byType(EndButton));
      await settle();
      expect(find.text('Ja, beenden'), findsOneWidget);
      await tester.tap(find.text('Ja, beenden'));
      await settle();
    });
  });

  testWidgets('the menu closes by itself after five minutes while driving', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      await openMenu(tester, settle);
      expect(find.text(SoundTexts.menuTitle), findsOneWidget);
      await tester.pump(const Duration(minutes: 5, seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(SoundTexts.menuTitle), findsNothing);
      await endNavigation(tester, settle);
    });
  });

  testWidgets('the menu is shut after the navigation ended and a new one starts', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      await openMenu(tester, settle);
      await endNavigation(tester, settle);
      await _drive(tester, gps, settle);
      expect(find.text(SoundTexts.menuTitle), findsNothing);
      await endNavigation(tester, settle);
    });
  });

  for (final size in [
    const Size(360, 640),
    const Size(360, 760),
    const Size(360, 800),
    const Size(411, 891),
  ]) {
    testWidgets('portrait $size: one row of four buttons, the map keeps 50 percent', (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(tester, gps, settle);
        final expected = size.height < 700 ? 56.0 : (size.height <= 840 ? 60.0 : 64.0);
        final rects = [
          for (final key in ['speed', 'roadworks', 'closure', 'jam'])
            tester.getRect(find.byKey(ValueKey('action-$key')))
        ];
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].height, expected, reason: 'height at $size');
          expect(rects[i].width, greaterThanOrEqualTo(80), reason: 'width at $size');
          expect(rects[i].center.dy, rects[0].center.dy, reason: 'one row at $size');
          if (i > 0) expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right + 8 - 0.01));
        }
        expect(rects.first.left, 8);
        expect(size.width - rects.last.right, 8);
        final bar = tester.getRect(find.byType(DriveActionBar));
        final tacho = tester.getRect(find.byType(Speedometer));
        expect(bar.height, expected);
        expect(tacho.height, lessThanOrEqualTo(size.height < 700 ? 80 : (size.height <= 840 ? 88 : 96)));
        expect(bar.height + tacho.height, lessThanOrEqualTo(0.24 * size.height + 0.5));
        final banner = tester.getRect(find.byType(ManeuverBanner));
        final foot = tester.getRect(find.byType(NavigationBottomBar));
        final map = foot.top - banner.bottom - bar.height - tacho.height;
        expect(map, greaterThanOrEqualTo((size.height < 700 ? 0.46 : 0.5) * size.height), reason: 'map at $size');
        expect(tacho.bottom, lessThanOrEqualTo(bar.top));
        await endNavigation(tester, settle);
      });
    });
  }

  testWidgets('landscape 760x360: one row, 64 dp high, at least 64 dp wide (the column is 300 dp), nothing overlaps', (tester) async {
    await runNavi(tester, const Size(760, 360), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      for (final key in ['speed', 'roadworks', 'closure', 'jam']) {
        final r = tester.getSize(find.byKey(ValueKey('action-$key')));
        expect(r.height, 64, reason: key);
        expect(r.width, greaterThanOrEqualTo(64), reason: key);
      }
      final bar = tester.getRect(find.byType(DriveActionBar));
      expect(bar.height, 64);
      expect(tester.getRect(find.byType(Speedometer)).bottom, lessThanOrEqualTo(bar.top));
      expect(bar.right, lessThanOrEqualTo(tester.getRect(find.byType(EndButton)).left));
      expect(tester.getSize(find.byType(EndButton)), const Size(56, 56));
      await endNavigation(tester, settle);
    });
  });
}
