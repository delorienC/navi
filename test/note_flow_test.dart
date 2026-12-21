import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/osm_notes_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/note_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

/// Answers every server, and remembers who was asked.
class _Spy extends FakeServers {
  final hosts = <String>[];
  @override
  http.Response answer(http.Request request) {
    hosts.add(request.url.host);
    return super.answer(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('collecting and showing in the controller', () {
    late NaviController c;
    late DateTime now;
    late List<http.Request> osm;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 21, 9);
      osm = [];
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
        storage: StorageService(),
        voice: TestVoice(),
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(
            client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
        osmNotes: OsmNotesService(client: MockClient((r) async {
          osm.add(r);
          return http.Response('', 200);
        })),
        now: () => now,
        arrivalTimeout: const Duration(milliseconds: 40),
      );
    });

    tearDown(() => c.dispose());

    Future<void> startDriving() async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation();
    }

    test('roadworks and closure are collected, a taken back closure and a jam are not', () async {
      await startDriving();
      c.reports.add(ReportKind.roadworks, _start, kmh: 60);
      final closure = c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.reports.add(ReportKind.jam, const LatLng(50.01, 10.0));
      expect(c.notes.list.map((n) => n.kind), [NoteKind.roadworks, NoteKind.closure]);
      c.reports.remove(closure.id);
      expect(c.notes.list.map((n) => n.kind), [NoteKind.roadworks]);
      c.reports.endRoadworks(const LatLng(50.002, 10.0));
      expect(c.notes.list.single.ended, isTrue);
    });

    test('ending while standing shows the list at once; it is handed over once', () async {
      await startDriving();
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.applyPosition(_start, speed: 0);
      c.stopNavigation();
      expect(c.prompt.ready, isTrue);
      expect(c.notes.isEmpty, isTrue);
      expect(c.prompt.take(), hasLength(1));
      expect(c.prompt.take(), isNull);
      expect(osm, isEmpty); // nothing goes out without a tap
    });

    test('ending while driving waits until the car has stood for five seconds', () async {
      await startDriving();
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.applyPosition(const LatLng(50.001, 10.0), speed: 14);
      c.stopNavigation();
      expect(c.prompt.ready, isFalse);
      c.applyPosition(const LatLng(50.001, 10.0), speed: 0);
      now = now.add(const Duration(seconds: 3));
      c.applyPosition(const LatLng(50.001, 10.0), speed: 0);
      expect(c.prompt.ready, isFalse);
      now = now.add(const Duration(seconds: 3));
      c.applyPosition(const LatLng(50.001, 10.0), speed: 0);
      expect(c.prompt.ready, isTrue);
    });

    test('arrival with the navigation ending by itself shows the list too', () async {
      await startDriving();
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      for (var m = 1; m <= 18; m++) {
        c.applyPosition(LatLng(50 + m * 0.001, 10.0), speed: m < 18 ? 14 : 0);
      }
      c.applyPosition(const LatLng(50.018, 10.0), speed: 0);
      expect(c.nav!.arrived, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(c.navigating, isFalse);
      expect(c.prompt.ready, isTrue);
    });

    test('an empty drive shows nothing, a new drive drops an unanswered list', () async {
      await startDriving();
      c.stopNavigation();
      expect(c.prompt.ready, isFalse);
      await startDriving();
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.applyPosition(_start, speed: 0);
      c.stopNavigation();
      await startDriving();
      expect(c.prompt.ready, isFalse);
      expect(c.notes.isEmpty, isTrue);
    });
  });

  group('in the app', () {
    /// Starts a drive, reports roadworks (60) and ends it with the driver at [speed] m/s.
    Future<void> driveAndEnd(WidgetTester tester, _Spy servers, double speed,
        Future<void> Function(Future<void> Function() settle) after) async {
      await runNavi(tester, const Size(412, 915), servers, (gps, settle) async {
        gps.positions.add(fix(50, 10));
        await settle();
        tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
            const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
        await settle();
        await tester.tap(find.text('Starten'));
        await settle();
        expect(find.byType(NoteRow), findsNothing); // nothing while driving
        await tester.tap(find.byKey(const ValueKey('action-roadworks')));
        await settle();
        await tester.tap(find.byKey(const ValueKey('pick-sign-60')));
        await settle();
        gps.positions.add(fix(50.0005, 10, speed: speed));
        await settle();
        expect(find.byType(NoteRow), findsNothing);
        await endNavigation(tester, settle);
        await after(settle);
        // The drive's own fixes after the end.
        gps.positions.add(fix(50.0005, 10, speed: 0));
        await settle();
      });
    }

    testWidgets('after ending at a standstill the list shows the roadworks; "Nicht senden" sends nothing',
        (tester) async {
      final servers = _Spy();
      await driveAndEnd(tester, servers, 0, (settle) async {
        expect(find.text(Texts.osmListTitle), findsOneWidget);
        expect(find.byType(NoteRow), findsOneWidget);
        expect(find.textContaining('Baustelle mit Tempolimit 60 km/h'), findsOneWidget);
        await tester.tap(find.text(Texts.osmSkip));
        await settle();
        expect(find.text(Texts.osmListTitle), findsNothing);
      });
      expect(servers.hosts, isNot(contains('api.openstreetmap.org')));
    });

    testWidgets('ending while still driving does not open the list', (tester) async {
      final servers = _Spy();
      await driveAndEnd(tester, servers, 14, (settle) async {
        expect(find.text(Texts.osmListTitle), findsNothing);
      });
      expect(servers.hosts, isNot(contains('api.openstreetmap.org')));
    });
  });
}
