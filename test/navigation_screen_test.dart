import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/end_slider.dart';
import 'package:navi/widgets/speed_sign_row.dart';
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
          const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
      await settle();
      expectAttributionAbove(find.text('Testort').last);
      await tester.tap(find.text('Starten'));
      await settle();
      expectAttributionAbove(find.byType(EndSlider));
      expect(find.byType(SpeedSignRow), findsOneWidget);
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

      await tester.tap(find.byTooltip('Head-up-Anzeige'));
      await settle();
      expect(find.textContaining('Bedienen nur bei stehendem'), findsOneWidget);
      expect(find.byType(SpeedSignRow), findsNothing);
      expect(find.byType(EndSlider), findsNothing);
      await tester.tap(find.text('Verstanden'));
      await settle();
      expect(find.textContaining('Bedienen nur bei stehendem'), findsNothing);
      await tester.tap(find.byTooltip('Schließen'));
      await settle();
      expect(find.byTooltip('Head-up-Anzeige'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool('head_up_hint_seen'), isTrue);

      await slideToEnd(tester, settle);
    });
  });
}
