import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/traffic_models.dart';
import 'package:navi/widgets/navi_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _at(double metres) => LatLng(50 + metres * _m, 10);
final _line = [_at(0), _at(2000)];
final _route = RouteResult(
  points: _line,
  steps: const [],
  distance: 2000,
  duration: 72,
  mode: TravelMode.car,
  cumulative: cumulativeDistances(_line),
);

RouteTrafficEvent _event(double at, TrafficKind kind, {bool accident = false, String? cause}) => RouteTrafficEvent(
  event: TrafficEvent(
    id: '$at',
    road: 'A3',
    kind: kind,
    title: '',
    subtitle: '',
    description: '',
    position: _at(at),
    geometry: [_at(at), _at(at + 10)],
    blocked: false,
    future: false,
    accident: accident,
    cause: cause,
  ),
  alongStart: at,
  alongEnd: at + 10,
  offset: 0,
  blocksRoute: false,
);

/// One report for every label there is.
final _reports = {
  'Stau, A3': _event(100, TrafficKind.jam),
  'Baustelle, A3': _event(300, TrafficKind.roadworks),
  'Sperrung, A3': _event(500, TrafficKind.closure),
  'Unfall voraus, A3': _event(700, TrafficKind.accident, accident: true),
  'Stau mit Unfall, A3': _event(900, TrafficKind.jam, accident: true),
  'Warnung: Fahrbahnschäden, A3': _event(1100, TrafficKind.hazard, cause: 'Fahrbahnschäden'),
  'Verkehrswarnung, A3': _event(1300, TrafficKind.hazard),
};

class _Traffic extends TrafficService {
  @override
  Future<TrafficReport> reportFor(RouteResult route) async =>
      TrafficReport(roads: const ['A3'], events: _reports.values.toList());
}

void main() {
  testWidgets('every report on the map has its label and opens from a screen reader', (t) async {
    final semantics = t.ensureSemantics();
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final off = MockClient((_) async => http.Response('', 503));
    final c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: off),
      router: RoutingService(client: off),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      traffic: _Traffic(),
    );
    addTearDown(c.dispose);
    await c.traffic.load(_route);
    final map = MapController();
    final opened = <RouteTrafficEvent>[];
    await t.pumpWidget(
      MaterialApp(
        home: NaviMap(
          controller: c,
          mapController: map,
          onReady: () {},
          onMoved: (_, _) {},
          onTap: () {},
          onTrafficTap: opened.add,
        ),
      ),
    );
    map.move(_at(700), 15);
    await t.pump();

    for (final MapEntry(key: label, value: report) in _reports.entries) {
      // The whole label: no "!" or "i" of the sign beside it.
      final node = find.semantics.byPredicate((n) => n.label == label);
      expect(node, findsOne, reason: label);
      expect(node.evaluate().single, isSemantics(isButton: true, hasTapAction: true));
      t.semantics.tap(node);
      expect(opened.last, report);
    }
    expect(find.semantics.byPredicate((n) => n.label == '!' || n.label == 'i'), findsNothing);
    semantics.dispose();
  });
}
