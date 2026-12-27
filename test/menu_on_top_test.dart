import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/map_menu.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/harness.dart';

Future<void> _start(WidgetTester tester, Future<void> Function() settle, FakeGeolocator gps) async {
  gps.positions.add(fix(50, 10));
  await settle();
  tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
    const TapPosition(Offset.zero, Offset.zero),
    const LatLng(50.01, 10),
  );
  await settle();
  await tester.ensureVisible(find.text('Starten'));
  await tester.tap(find.text('Starten'));
  await settle();
}

/// Index of the child of the overlay's stack that holds a widget of [type].
int _layer(WidgetTester tester, Type type) {
  final stack = tester.widget<Stack>(
    find.descendant(of: find.byType(NavigationOverlay), matching: find.byType(Stack)).first,
  );
  for (var i = 0; i < stack.children.length; i++) {
    final holds = find.descendant(of: find.byWidget(stack.children[i]), matching: find.byType(type));
    if (holds.evaluate().isNotEmpty) return i;
  }
  return -1;
}

void main() {
  // A small phone held upright (5.7 inch, 360 x 760 dp): the open menu reaches
  // down over the LED display and the report buttons and must lie on top.
  testWidgets('portrait: the menu is drawn above the LED display and the buttons', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _start(tester, settle, gps);
      await openMenu(tester, settle);
      final menu = _layer(tester, MapMenu);
      expect(menu, greaterThan(_layer(tester, Speedometer)));
      expect(menu, greaterThan(_layer(tester, DriveActionBar)));
      await openMenu(tester, settle); // closes it again
      await endNavigation(tester, settle);
    });
  });
}
