import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/widgets/map_menu.dart';
import 'package:navi/widgets/own_mark.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_marks_layer.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

Position _at(int s) => Position(
    latitude: 50 + s * 0.00012, longitude: 10, timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: s)),
    accuracy: 5, altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 14, speedAccuracy: 0);

LatLng _p(double lat, [double lon = 10]) => LatLng(lat, lon);

String _trail(int kmh, LatLng from, LatLng to) => OwnTrail(
    sign: kmh, kmh: kmh, roadClass: RoadClass.rural, from: from, to: to,
    startedAt: DateTime(2026, 12, 20), endedAt: DateTime(2026, 12, 20), path: [from, to]).encode();

/// The road goes north on 10.0; the others stand beside it, on a crossing road
/// or on the other side of the road.
Map<String, Object> _stored() => {
      'note_settings': '{"ask":false,"send":false}',
      'own_trails': [
        _trail(70, _p(50.003), _p(50.005)),
        _trail(30, _p(50.003, 10.002), _p(50.005, 10.002)),
        _trail(40, _p(50.006, 9.9999), _p(50.004, 9.9999)),
      ],
      'sign_game': jsonEncode({
        'version': 2,
        'on': true,
        'signs': [
          for (final (i, (kind, lat, lon, course)) in const [
            ('stop', 50.0030, 10.0, 0.0),
            ('trafficLight', 50.0032, 10.002, 0.0), // 140 m to the side
            ('priorityRoad', 50.0034, 10.0, 90.0), // on a crossing road
            ('parking', 50.0036, 9.9999, 180.0), // the other side
          ].indexed)
            jsonEncode({'id': i, 'kind': kind, 'lat': lat, 'lon': lon, 'bearing': course}),
        ],
      }),
    };

void main() {
  for (final navigating in [true, false]) {
    for (final size in const [Size(360, 760), Size(375, 667), Size(412, 915)]) {
      testWidgets('${navigating ? 'navigation' : 'free drive'} $size: only the signs on the way are shown, in the row at the top',
          (tester) async {
        await runNavi(tester, size, FakeServers(), prefs: _stored(), (gps, settle) async {
          gps.positions.add(_at(0));
          await settle();
          if (navigating) {
            tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
                const TapPosition(Offset.zero, Offset.zero), _p(50.01));
            await settle();
            await tester.ensureVisible(find.text('Starten'));
            await tester.tap(find.text('Starten'));
            await settle();
          }
          for (var s = 1; s < 12; s++) {
            gps.positions.add(_at(s));
            await settle();
          }
          final onMap = tester.widget<SignMarksLayer>(find.byType(SignMarksLayer)).signs;
          expect([for (final s in onMap) s.kind.name], ['stop']);
          expect([for (final m in tester.widget<OwnMarksLayer>(find.byType(OwnMarksLayer)).marks) m.kmh], [70]);
          // The row: under the buttons, far above the speedometer and the car.
          final row = tester.getRect(find.byType(SignColumn));
          final menu = tester.getRect(find.byType(MapMenu));
          expect(row.left, 12);
          expect(row.top, greaterThanOrEqualTo(menu.top + MapMenu.size));
          expect(row.right, lessThan(size.width - 100));
          expect(row.bottom, lessThan(size.height * 0.45));
          expect(row.overlaps(tester.getRect(find.byType(Speedometer))), isFalse);
        });
      });
    }
  }

  test('a report knows the direction it was made in, also after saving', () {
    final r = RoadReport(id: 'a', kind: ReportKind.roadworks, position: _p(50), madeAt: DateTime(2026), bearing: 90);
    expect(RoadReport.decode(r.encode())!.bearing, 90);
  });
}
