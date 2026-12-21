import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/texts.dart';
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
    testWidgets('portrait $size: menu top left, tacho and bar bottom left, end bottom right',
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
        expect(menu.left, lessThan(size.width / 4));
        expect(menu.top, greaterThanOrEqualTo(banner.bottom));
        expect(bar.height, actionBarHeight(false, size.height));
        expect(bar.height, size.height < 700 ? 120 : 136);
        expect(end.size, const Size(56, 56));
        expect(screen.contains(end.bottomRight), isTrue);
        expect(bar.right, lessThanOrEqualTo(end.left));
        expect(tacho.bottom, lessThanOrEqualTo(bar.top));
        expect(tacho.left, lessThan(size.width / 4));
        expect(tacho.top, greaterThan(menu.bottom));

        // The menu opens downwards and never covers the banner.
        await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
        await settle();
        for (final entry in ['Ton aus', 'Übersicht', Texts.menuHeadUp]) {
          final r = tester.getRect(find.text(entry));
          expect(r.top, greaterThan(menu.bottom));
          expect(r.overlaps(banner), isFalse);
        }
        await tester.tap(find.byKey(const ValueKey('map-menu-toggle')));
        await settle();
        expect(find.text('Ton aus'), findsNothing);
        await endNavigation(tester, settle);
      });
    });
  }

  testWidgets('the menu closes by itself after five minutes while driving', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      await openMenu(tester, settle);
      expect(find.text('Ton aus'), findsOneWidget);
      await tester.pump(const Duration(minutes: 5, seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ton aus'), findsNothing);
      await endNavigation(tester, settle);
    });
  });

  testWidgets('the menu is shut after the navigation ended and a new one starts', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _drive(tester, gps, settle);
      await openMenu(tester, settle);
      await endNavigation(tester, settle);
      await _drive(tester, gps, settle);
      expect(find.text('Ton aus'), findsNothing);
      await endNavigation(tester, settle);
    });
  });

  for (final size in [
    const Size(360, 640),
    const Size(360, 760),
    const Size(360, 800),
    const Size(411, 891),
  ]) {
    testWidgets('portrait $size: buttons 56 to 64 dp high, the map keeps 35 percent', (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        await _drive(tester, gps, settle);
        final expected = size.height < 700 ? 56.0 : (size.height <= 840 ? 60.0 : 64.0);
        for (final key in ['speed', 'roadworks', 'closure', 'jam']) {
          final r = tester.getSize(find.byKey(ValueKey('action-$key')));
          expect(r.height, expected, reason: '$key at $size');
          expect(r.width, greaterThanOrEqualTo(130), reason: '$key at $size');
        }
        final bar = tester.getRect(find.byType(DriveActionBar));
        final tacho = tester.getRect(find.byType(Speedometer));
        expect(bar.height, 2 * expected + 8);
        if (size.height <= 800) expect(tacho.height, lessThanOrEqualTo(112));
        expect(bar.height + tacho.height, lessThanOrEqualTo(0.32 * size.height + 0.5));
        final banner = tester.getRect(find.byType(ManeuverBanner));
        final foot = tester.getRect(find.byType(NavigationBottomBar));
        final map = foot.top - banner.bottom - bar.height - tacho.height;
        expect(map, greaterThanOrEqualTo(0.35 * size.height), reason: 'map at $size');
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
      await endNavigation(tester, settle);
    });
  });
}
