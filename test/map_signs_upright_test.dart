import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_marks.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/widgets/map_signs.dart';
import 'package:navi/widgets/navi_map.dart';
import 'package:navi/widgets/report_marker.dart';
import 'package:navi/widgets/sign_groups_layer.dart';
import 'package:navi/widgets/tempo_sign.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _spot = LatLng(50, 10);

/// With the map turned (driving direction up) a sign must stay readable.
void _expectUpright(WidgetTester t, Finder f) {
  final box = t.renderObject<RenderBox>(f);
  final left = box.localToGlobal(Offset.zero);
  final right = box.localToGlobal(Offset(box.size.width, 0));
  expect(right.dy - left.dy, moreOrLessEquals(0, epsilon: 0.01));
  expect(right.dx, greaterThan(left.dx));
}

void main() {
  testWidgets('own limits stay upright on a turned map', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          options: const MapOptions(initialCenter: _spot, initialZoom: 16, initialRotation: 130),
          children: [
            SignGroupsLayer(signs: [limitSign(const OwnMark(_spot, 50))]),
          ],
        ),
      ),
    );
    _expectUpright(t, find.byType(TempoSign));
  });

  testWidgets('reported roadworks stay upright on a turned map', (t) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.setRoadReports([
      RoadReport(id: 'a', kind: ReportKind.roadworks, position: _spot, madeAt: DateTime.now(), kmh: 50).encode(),
    ]);
    final c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: storage,
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
    addTearDown(c.dispose);
    await c.reports.load();
    final map = MapController();
    await t.pumpWidget(
      MaterialApp(
        home: NaviMap(
          controller: c,
          mapController: map,
          onReady: () {},
          onMoved: (_, _) {},
          onTap: () {},
          onTrafficTap: (_) {},
        ),
      ),
    );
    map.moveAndRotate(_spot, 16, 130);
    await t.pump();
    _expectUpright(t, find.byType(ReportMarker));
  });
}
