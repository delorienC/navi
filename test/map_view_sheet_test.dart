import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/navi_map.dart';

import 'support/harness.dart';

void main() {
  testWidgets('every choice works at once and the fields are big enough', (tester) async {
    final seen = <MapViewSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: const MapViewSettings(), onChanged: seen.add),
        ),
      ),
    );
    await tester.tap(find.text(Texts.mapNightAlways));
    await tester.pump();
    expect(seen.last.night, NightMap.always);
    await tester.tap(find.text(Texts.mapOrientationNorth));
    await tester.pump();
    expect(seen.last.orientation, MapOrientation.north);
    expect(seen.last.night, NightMap.always);
    await tester.tap(find.text(Texts.mapZoomFar));
    await tester.pump();
    expect(seen.last.zoom, MapZoom.far);
    for (final b in tester.widgetList(find.byWidgetPredicate((w) => w is SegmentedButton))) {
      expect(tester.getSize(find.byWidget(b)).height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('while driving the fourth button opens the map view and the style is kept', (tester) async {
    await runNavi(tester, const Size(2424 / 2.625, 1080 / 2.625), FakeServers(), (gps, settle) async {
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
      await openMenu(tester, settle);
      await tester.ensureVisible(find.text(Texts.menuMapView)); // the menu scrolls
      await tester.tap(find.text(Texts.menuMapView));
      await settle();
      expect(find.text(Texts.mapViewTitle), findsOneWidget);
      await tester.ensureVisible(find.text(Texts.mapNightAlways)); // the sheet scrolls
      await tester.pump();
      await tester.tap(find.text(Texts.mapNightAlways));
      await settle();
      expect(tester.widget<NaviMap>(find.byType(NaviMap)).night!.value, isTrue);
      expect((await StorageService().mapView()).night, NightMap.always);
    });
  });
}
