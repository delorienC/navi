import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/navi_map.dart';

import 'support/harness.dart';

void main() {
  testWidgets('turning the phone fits the route into the map anew', (tester) async {
    await runNavi(tester, const Size(411, 923), FakeServers(), (gps, settle) async {
      gps.positions.add(fix(50, 10));
      await settle();
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50.01, 10),
      );
      await settle();
      for (final size in const [Size(923, 411), Size(411, 923)]) {
        tester.view.physicalSize = size;
        await settle();
        final map = tester.widget<NaviMap>(find.byType(NaviMap));
        final area = tester.getRect(find.byType(FlutterMap));
        final search = tester.getRect(find.byType(TextField));
        for (final p in map.controller.route!.points) {
          final at = map.mapController.camera.latLngToScreenOffset(p) + area.topLeft;
          expect(at.dy, inInclusiveRange(search.bottom, area.bottom - 24), reason: '$size');
          expect(at.dx, inInclusiveRange(area.left, area.right), reason: '$size');
        }
      }
    });
  });
}
