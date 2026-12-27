import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

void main() {
  testWidgets('navigation warns without GPS, opens and closes the head-up view', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      void expectAttributionAbove(Finder panel) {
        final attribution = tester.getRect(find.textContaining('© OpenStreetMap'));
        expect(attribution.bottom, lessThan(tester.getRect(panel).top));
        expect(attribution.left, greaterThanOrEqualTo(0));
      }

      gps.positions.add(fix(50, 10));
      await settle();
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50.01, 10),
      );
      await settle();
      expectAttributionAbove(find.text('Testort').last);
      await tester.tap(find.text('Starten'));
      await settle();
      // The action bar stands above the notice and does not cover it.
      expect(
        tester.getRect(find.textContaining('© OpenStreetMap')).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(DriveActionBar)).bottom),
      );
      expect(find.byType(DriveActionBar), findsOneWidget);
      expect(find.text('Der Route folgen'), findsOneWidget);
      expect(find.text('Ziel erreicht'), findsNothing);
      expect(find.text('Kein GPS'), findsNothing);

      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Kein GPS'), findsOneWidget);
      gps.positions.add(fix(50, 10));
      await settle();
      expect(find.text('Kein GPS'), findsNothing);

      gps.positions.addError(const LocationServiceDisabledException());
      await settle();
      expect(find.text('Kein GPS'), findsOneWidget);

      await openMenu(tester, settle);
      await tester.ensureVisible(find.text(Texts.menuHeadUp)); // the menu scrolls
      await settle();
      await tester.tap(find.text(Texts.menuHeadUp));
      await settle();
      expect(find.textContaining('Bedienen nur bei stehendem'), findsOneWidget);
      expect(find.byType(DriveActionBar), findsNothing);
      expect(find.byType(EndButton), findsNothing);
      await tester.tap(find.text('Verstanden'));
      await settle();
      expect(find.textContaining('Bedienen nur bei stehendem'), findsNothing);
      await tester.tap(find.byTooltip('Schließen'));
      await settle();
      expect(find.byKey(const ValueKey('map-menu-toggle')), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool('head_up_hint_seen'), isTrue);

      await endNavigation(tester, settle);
    });
  });
}
