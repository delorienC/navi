import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/note_center.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/note_queue.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/osm_notes_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/logic/note_settings.dart';
import 'package:navi/widgets/end_button.dart';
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
  setUpAll(() => NoteCenter.enabled = true);
  tearDownAll(() => NoteCenter.enabled = false);
  TestWidgetsFlutterBinding.ensureInitialized();

  group('wiring in the controller', () {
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
        overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
        osmNotes: OsmNotesService(
          client: MockClient((r) async {
            osm.add(r);
            return http.Response('', 200);
          }),
        ),
        now: () => now,
        arrivalTimeout: const Duration(milliseconds: 40),
      );
    });

    tearDown(() => c.dispose());

    Future<void> startDriving({bool send = false}) async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation(sendNotes: send);
    }

    test('with permission a report is scheduled, taking it back unschedules it', () async {
      await startDriving(send: true);
      c.reports.add(ReportKind.roadworks, _start, kmh: 60);
      final closure = c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.reports.add(ReportKind.jam, const LatLng(50.01, 10.0));
      expect(c.noteCenter.dispatcher.pending, 2);
      c.reports.remove(closure.id);
      expect(c.noteCenter.dispatcher.pending, 1);
      expect(osm, isEmpty); // nothing before the pause is over
    });

    test('while sending is switched off nothing goes out, not even with an old "yes" or a waiting note', () async {
      NoteCenter.enabled = false;
      addTearDown(() => NoteCenter.enabled = true);
      SharedPreferences.setMockInitialValues({
        'note_settings': const NoteSettings(ask: false, send: true).encode(),
        'note_queue': [QueuedNote(kind: NoteKind.closure, position: _start, text: 'x', queuedAt: now).encode()],
      });
      await c.loadStored();
      await startDriving(send: true);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      expect(c.noteCenter.dispatcher.pending, 0);
      expect(c.canSwitchNotes, isFalse);
      c.setSendingNotes(true);
      expect(c.sendingNotes, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(osm, isEmpty);
    });

    test('without permission, and on a simulated drive, nothing is scheduled', () async {
      await startDriving();
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      expect(c.noteCenter.dispatcher.pending, 0);
      c.stopNavigation();
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation(simulate: true, sendNotes: true);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      expect(c.noteCenter.dispatcher.pending, 0);
      c.stopNavigation();
    });

    test('switching sending off during the drive drops the waiting notes at once', () async {
      await startDriving(send: true);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      expect(c.noteCenter.dispatcher.pending, 1);
      expect(c.setSendingNotes(false), 1);
      expect(c.sendingNotes, isFalse);
      expect(c.noteCenter.dispatcher.pending, 0);
      c.reports.add(ReportKind.closure, const LatLng(50.012, 10.0)); // arises while off
      expect(c.noteCenter.dispatcher.pending, 0);
    });

    test('switching sending on during the drive counts for new notes only', () async {
      await startDriving();
      expect(c.sendingNotes, isFalse);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0)); // while off
      c.setSendingNotes(true);
      expect(c.noteCenter.dispatcher.pending, 0);
      c.reports.add(ReportKind.closure, const LatLng(50.012, 10.0));
      expect(c.noteCenter.dispatcher.pending, 1);
    });

    test('a simulated drive cannot be switched to sending', () async {
      c.applyPosition(_start);
      await c.selectPlace(_goal);
      c.startNavigation(simulate: true, sendNotes: true);
      expect(c.canSwitchNotes, isFalse);
      c.setSendingNotes(true);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      expect(c.noteCenter.dispatcher.pending, 0);
      c.stopNavigation();
    });

    test('a note that is scheduled when the drive ends is not lost', () async {
      await startDriving(send: true);
      c.reports.add(ReportKind.closure, const LatLng(50.005, 10.0));
      c.stopNavigation();
      expect(c.noteCenter.dispatcher.pending, 1);
    });

    test('the choice is kept and starts as "ask, do not send"', () async {
      expect(c.noteSettings, const NoteSettings());
      await c.setNoteSettings(const NoteSettings(ask: false, send: true));
      expect(await StorageService().noteSettings(), const NoteSettings(ask: false, send: true));
    });
  });

  group('in the app', () {
    Future<void> toDestination(WidgetTester tester, FakeGeolocator gps, Future<void> Function() settle) async {
      gps.positions.add(fix(50, 10));
      await settle();
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50.01, 10),
      );
      await settle();
    }

    final ask = {'note_settings': const NoteSettings().encode()};

    testWidgets('"Starten" asks first; "Nein" starts the drive without sending', (tester) async {
      final servers = _Spy();
      await runNavi(tester, const Size(412, 915), servers, (gps, settle) async {
        await toDestination(tester, gps, settle);
        await tester.tap(find.text('Starten'));
        await settle();
        expect(find.text(Texts.osmAskTitle), findsOneWidget);
        expect(find.byType(EndButton), findsNothing); // not started yet
        await tester.tap(find.byKey(const ValueKey('note-ask-no')));
        await settle();
        expect(find.text(Texts.osmAskTitle), findsNothing);
        expect(find.byType(EndButton), findsWidgets);
      }, prefs: ask);
      expect(servers.hosts, isNot(contains('api.openstreetmap.org')));
    });

    testWidgets('"Ja" with a tick on "Nicht mehr fragen" saves the answer; the next start does not ask', (
      tester,
    ) async {
      await runNavi(tester, const Size(412, 915), _Spy(), (gps, settle) async {
        await toDestination(tester, gps, settle);
        await tester.tap(find.text('Starten'));
        await settle();
        await tester.tap(find.byKey(const ValueKey('note-ask-never')));
        await tester.tap(find.byKey(const ValueKey('note-ask-yes')));
        await settle();
        expect(await StorageService().noteSettings(), const NoteSettings(ask: false, send: true));
        await endNavigation(tester, settle);
        await toDestination(tester, gps, settle);
        await tester.tap(find.text('Starten'));
        await settle();
        expect(find.text(Texts.osmAskTitle), findsNothing);
        expect(find.byType(EndButton), findsWidgets);
      }, prefs: ask);
    });

    testWidgets('the back key counts as "No" for this drive and saves nothing', (tester) async {
      await runNavi(tester, const Size(412, 915), _Spy(), (gps, settle) async {
        await toDestination(tester, gps, settle);
        await tester.tap(find.text('Starten'));
        await settle();
        await tester.binding.handlePopRoute();
        await settle();
        expect(find.byType(EndButton), findsWidgets);
        expect(await StorageService().noteSettings(), const NoteSettings());
      }, prefs: ask);
    });

    testWidgets('a limit entered while driving shows the hint with "Rückgängig"', (tester) async {
      await runNavi(tester, const Size(412, 915), _Spy(), (gps, settle) async {
        await toDestination(tester, gps, settle);
        await tester.tap(find.text('Starten'));
        await settle();
        await tester.tap(find.byKey(const ValueKey('note-ask-yes')));
        await settle();
        await tester.tap(find.byKey(const ValueKey('action-roadworks')));
        await settle();
        await tester.tap(find.byKey(const ValueKey('pick-sign-60')));
        await settle();
        expect(find.text(Texts.osmPendingHint), findsOneWidget);
        await tester.tap(find.text(Texts.detourUndo).last);
        await settle();
      }, prefs: ask);
    });
  });
}
