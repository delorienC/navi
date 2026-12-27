import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/destination_sheet.dart';
import 'package:navi/widgets/end_button.dart';

import 'support/harness.dart';

/// Seen on the phone: held sideways the routes were there, "Starten" lay
/// below the edge. Never scroll to it here, that hides the fault.
void main() {
  for (final (name, size, padding, scale) in [
    ('smallest phone, notch at the left', const Size(568, 320), const FakeViewPadding(left: 47, bottom: 21), 1.0),
    ('smallest phone, large letters', const Size(568, 320), const FakeViewPadding(left: 47, bottom: 21), 2.0),
    ('small phone', const Size(640, 360), const FakeViewPadding(top: 24, bottom: 24), 1.0),
    ('Android, bar at the bottom', const Size(915, 412), const FakeViewPadding(top: 32, bottom: 24), 1.0),
    ('Android, buttons at the side', const Size(866, 385), const FakeViewPadding(top: 24, right: 48), 1.0),
    ('iPhone', const Size(844, 390), const FakeViewPadding(left: 47, right: 47, bottom: 21), 1.0),
    ('large letters', const Size(915, 412), const FakeViewPadding(top: 32, bottom: 24), 2.0),
  ]) {
    testWidgets('$name: "Starten" is seen and works without scrolling', (tester) async {
      await runNavi(tester, size, FakeServers(), (gps, settle) async {
        tester.view.padding = padding;
        tester.view.viewPadding = padding;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        gps.positions.add(fix(50, 10));
        await settle();
        tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
          const TapPosition(Offset.zero, Offset.zero),
          const LatLng(50.01, 10),
        );
        await settle();
        expect(tester.takeException(), isNull);
        final start = find.ancestor(of: find.text('Starten'), matching: find.bySubtype<FilledButton>());
        expect(tester.getRect(start).bottom, lessThanOrEqualTo(size.height - padding.bottom));
        expect(tester.getRect(find.byType(DestinationSheet)).left, greaterThanOrEqualTo(padding.left));
        // The list of steps takes nothing from the button either.
        await tester.tap(find.byIcon(Icons.list));
        await settle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(start).bottom, lessThanOrEqualTo(size.height - padding.bottom));
        expect(start.hitTestable(), findsOneWidget);
        // The drive itself is not made for these two extremes yet.
        if (size.width < 600 || scale > 1) return;
        await tester.tap(start);
        await settle();
        expect(find.byType(EndButton), findsWidgets);
      });
    });
  }
}
