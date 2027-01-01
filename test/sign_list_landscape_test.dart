import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/end_button.dart';
import 'package:navi/widgets/map_menu.dart';
import 'package:navi/widgets/mic_status.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/speed_widgets.dart';

import 'support/harness.dart';
import 'support/known_roads.dart';

Position _at(int second) => Position(
  latitude: 50.0 + second * 0.00012,
  longitude: 10.0,
  timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 14,
  speedAccuracy: 0,
);

Map<String, Object> _stored() => {
  'note_settings': '{"ask":false,"send":false}',
  'sign_game': jsonEncode({
    'version': 2,
    'on': true,
    'signs': [
      for (final (i, (kind, lat)) in const [
        ('stop', 50.0026),
        ('priorityRoad', 50.0034),
        ('trafficLight', 50.0042),
      ].indexed)
        jsonEncode({'id': i, 'kind': kind, 'lat': lat, 'lon': 10.0, 'bearing': 0}),
    ],
  }),
};

final _inList = find.descendant(of: find.byType(SignColumn), matching: find.byType(SignIcon));
final _menu = find.byKey(const ValueKey('map-menu-toggle'));

void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  for (final navigating in [false, true]) {
    for (final (size, scale, sign) in [
      (const Size(760, 360), 1.0, 56.0),
      (const Size(760, 360), 1.3, 48.0),
      (const Size(640, 360), 1.3, 48.0),
    ]) {
      testWidgets('${navigating ? 'navigation' : 'free drive'} $size x$scale: '
          'the list at the left, the menu at the top right', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await runNavi(tester, size, FakeServers(), prefs: _stored(), (gps, settle) async {
          gps.positions.add(_at(0));
          await settle();
          if (navigating) {
            tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
              const TapPosition(Offset.zero, Offset.zero),
              const LatLng(50.01, 10),
            );
            await settle();
            await tester.ensureVisible(find.text('Starten'));
            await tester.tap(find.text('Starten'));
            await settle();
          }
          for (var s = 0; s < 14; s++) {
            gps.positions.add(_at(s));
            await settle();
          }
          await tester.tap(find.byKey(const ValueKey('action-speed')));
          await settle();
          await tester.tap(find.text('80').last);
          await settle();
          final list = tester.getRect(find.byType(SignColumn));
          final menu = tester.getRect(_menu);
          final panel = bannerColumnWidth(size.width);
          expect(menu.right, size.width - 8);
          expect(menu.top, 8);
          expect(list.top, 8);
          expect(list.left, panel + 12, reason: 'at the left of the map, where the menu was');
          expect(_inList, findsNWidgets(3), reason: 'limit and three places fit');
          expect({for (final s in tester.widgetList<SignIcon>(_inList)) s.size}, {sign});
          expect(find.byType(MapLimitSign), findsOneWidget);
          expect(tester.widget<MapLimitSign>(find.byType(MapLimitSign)).size, sign);
          expect(list.bottom, lessThanOrEqualTo(size.height));
          // The number of the limit stays readable in the small sign.
          final number = find.descendant(of: find.byType(MapLimitSign), matching: find.byType(FittedBox));
          if (number.evaluate().isNotEmpty) {
            expect(tester.getSize(number.first).width, greaterThanOrEqualTo(sign * 0.65));
          }
          for (final other in [
            _menu,
            find.byType(EndButton),
            find.byType(MicStatus),
            find.byType(OsmAttribution),
            find.byTooltip('Freie Fahrt beenden'),
            find.byTooltip('Zentrieren'),
            find.byTooltip('Suchen'),
          ]) {
            for (var i = 0; i < other.evaluate().length; i++) {
              final box = tester.getRect(other.at(i));
              if (box.isEmpty) continue;
              expect(list.overlaps(box), isFalse, reason: '$other $box over the list $list');
            }
          }
          // The open menu ends above the end button.
          await openMenu(tester, settle);
          final entries = tester.getRect(
            find.descendant(of: find.byType(MapMenu), matching: find.byType(SingleChildScrollView)),
          );
          final end = navigating ? find.byType(EndButton) : find.byTooltip('Freie Fahrt beenden');
          expect(entries.overlaps(tester.getRect(end)), isFalse);
        });
      });
    }
  }
}
