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
        expect(bar.height, 160);
        expect(end.size, const Size(64, 64));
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
}
