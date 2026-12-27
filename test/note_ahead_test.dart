import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/note_center.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_text.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/texts.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre / 0.6428);

void main() {
  setUpAll(() => NoteCenter.enabled = true);
  tearDownAll(() => NoteCenter.enabled = false);
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;
  late TestVoice voice;
  late DateTime now;
  late StorageService storage;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 10);
    speech = FakeSpeech();
    voice = TestVoice();
    storage = StorageService();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth(end: 50.045)))),
      storage: storage,
      voice: voice,
      speech: speech,
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });
  tearDown(() => c.dispose());

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 30));

  /// One fix per second at 50 km/h going north from [m], [east] metres to the east.
  Future<double> drive(double m, double metres, {double east = 0, double heading = 0}) async {
    var at = m;
    for (var i = 0; i < metres / 14; i++) {
      now = now.add(const Duration(seconds: 1));
      at += 14;
      c.applyPosition(
        _at(at, east: east),
        speed: 14,
        accuracy: 5,
        heading: heading,
        time: now,
      );
    }
    await idle();
    return at;
  }

  Future<void> navigate() async {
    c.applyPosition(_at(0), speed: 14, accuracy: 5, heading: 0, time: now);
    await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: _at(5000)));
    c.startNavigation(sendNotes: true);
    await idle();
  }

  Future<void> say(String text) async {
    speech.say(text);
    await idle();
  }

  RoadReport? works() => c.reports.ofKind(ReportKind.roadworks);

  int pending() => c.noteCenter.dispatcher.pending;

  group('notes to OpenStreetMap', () {
    test('an announced roadworks makes no note, not even when the car has reached it', () async {
      await navigate();
      await c.mic.enable();
      await drive(0, 300);
      await say('Baustelle 300 Meter voraus');
      expect(works()!.ahead, isTrue);
      expect(pending(), 0);
      await drive(300, 420);
      expect(works()!.ahead, isFalse, reason: 'reached');
      expect(works()!.announced, isTrue);
      expect(pending(), 0);
    });

    test('roadworks the driver saw are noted, "gone" takes that entry back', () async {
      await navigate();
      await c.mic.enable();
      await drive(0, 300);
      await say('Baustelle 70');
      expect(pending(), 1);
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle weg');
      expect(pending(), 0);
    });

    test('"Baustelle weg" for earlier roadworks is noted, "zurück" takes it back', () async {
      c.reports.add(ReportKind.roadworks, _at(300), kmh: 70);
      now = now.add(const Duration(hours: 2));
      await navigate();
      await c.mic.enable();
      await drive(0, 300);
      expect(pending(), 0, reason: 'made on another drive');
      await say('Baustelle weg');
      expect(works(), isNull);
      expect(pending(), 1);
      await say('zurück');
      expect(works(), isNotNull);
      expect(pending(), 0);
    });

    test('"Baustelle weg" for an announced spot is not noted', () async {
      await navigate();
      await c.mic.enable();
      await drive(0, 300);
      await say('Baustelle 300 Meter voraus');
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle weg');
      expect(works(), isNull);
      expect(pending(), 0);
    });
  });

  test('driving a new limit over old stretches turns its note into the "replaced" one', () async {
    await navigate();
    await c.mic.enable();
    await drive(0, 300);
    await say('Tempo 50');
    await drive(300, 300);
    await say('Tempo 70');
    await drive(600, 100);
    c.stopNavigation(); // the next drive, the same way
    now = now.add(const Duration(hours: 1));
    await navigate();
    await c.mic.enable();
    await drive(0, 300);
    await say('Tempo 70');
    // the test map knows no limit, so the entry for the map's value is made by hand
    c.noteCenter.ownLimitSet(_at(300), const SpeedLimit.kmh(70), const SpeedLimit.kmh(100));
    expect(c.noteCenter.notes.list.last.replaced, isFalse);
    await drive(300, 300); // over the 50 stretch of the drive before
    expect(c.noteCenter.notes.list.last.replaced, isTrue);
  });

  test('"zurück" after the replacing brings the old stretches back', () async {
    await navigate();
    await c.mic.enable();
    await drive(0, 300);
    await say('Tempo 50');
    await drive(300, 300);
    await say('Tempo 70');
    await drive(600, 100);
    c.stopNavigation();
    now = now.add(const Duration(hours: 1));
    await navigate();
    await c.mic.enable();
    await drive(0, 300);
    await say('Tempo 70');
    await drive(300, 300);
    expect((await storage.ownTrails()).where((t) => t.kmh == 50), isEmpty);
    now = now.add(const Duration(seconds: 5));
    await say('zurück');
    expect((await storage.ownTrails()).where((t) => t.kmh == 50), isNotEmpty);
  });

  test('"Baustelle weg" takes the saved limit stretch away, "zurück" brings it back', () async {
    await navigate();
    await c.mic.enable();
    await drive(0, 300);
    await say('Baustelle 70');
    await drive(300, 280);
    expect(c.limits.marks.map((m) => m.kmh), contains(70));
    now = now.add(const Duration(minutes: 4)); // no longer fresh
    await say('Baustelle weg');
    await idle();
    expect(c.limits.marks.map((m) => m.kmh), isNot(contains(70)));
    await say('zurück');
    await idle();
    expect(c.limits.marks.map((m) => m.kmh), contains(70));
    expect((await storage.ownTrails()).where((t) => t.kmh == 70), isNotEmpty, reason: 'the saved stretch is back');
  });

  group('in the game mode', () {
    setUp(() async {
      await navigate();
      await c.mic.enable();
      await say('Spielemodus');
      expect(c.game.on, isTrue);
      await drive(0, 300);
    });

    test('"Baustelle 2 Kilometer voraus" gives a point, "zurück" takes it back', () async {
      await say('Baustelle 2 Kilometer voraus');
      expect(works()!.ahead, isTrue);
      expect(c.game.points, 1);
      now = now.add(const Duration(seconds: 5));
      await say('zurück');
      expect(works(), isNull);
      expect(c.game.points, 0);
    });

    test('"Baustelle weg" is a correction: one point, "zurück" takes it back', () async {
      await say('Baustelle 300 Meter voraus');
      final before = c.game.points;
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle weg');
      expect(works(), isNull);
      expect(c.game.points, before + 1);
      now = now.add(const Duration(seconds: 5));
      await say('zurück');
      expect(works(), isNotNull);
      expect(c.game.points, before);
    });

    test('"Baustelle weg" with nothing there gives no point', () async {
      final before = c.game.points;
      await say('Baustelle weg');
      expect(c.game.points, before);
    });

    test('the hours after a limit work and the limit counts once', () async {
      await say('Tempo 50');
      expect(c.game.points, 1);
      await say('Uhrzeit 8 bis 16');
      expect(c.limits.own.window, isNotNull);
      expect(c.game.points, 1);
    });
  });

  group('the note texts', () {
    final t = DateTime(2026, 12, 22, 10, 5);
    const at = LatLng(50, 10);

    test('gone: its own text, one entry per place', () {
      final n = DriveNotes()
        ..addGone('1', false, at, t)
        ..addGone('2', false, at, t);
      expect(n.list.single.kind, NoteKind.roadworksGone);
      expect(noteBody(n.list.single), Texts.osmNoteRoadworksGone(noteStamp(t)));
    });

    test('a replaced limit is one note with the "replaced" text, not a second one', () {
      final n = DriveNotes()..addOwnLimit(at, const SpeedLimit.kmh(70), const SpeedLimit.kmh(50), t);
      final before = n.list.single;
      expect(noteBody(before), Texts.osmNoteSpeed(70, '50', noteStamp(t)));
      n.markReplaced(70);
      expect(n.list.length, 1);
      expect(n.list.single.id, before.id);
      expect(noteBody(n.list.single), Texts.osmNoteSpeedChanged(70, '50', noteStamp(t)));
    });

    test('replacing for a limit that was not entered changes nothing', () {
      final n = DriveNotes()..addOwnLimit(at, const SpeedLimit.kmh(70), const SpeedLimit.kmh(50), t);
      n.markReplaced(30);
      expect(noteBody(n.list.single), Texts.osmNoteSpeed(70, '50', noteStamp(t)));
    });

    test('a replaced limit stays one pending note', () async {
      await navigate();
      c.noteCenter.ownLimitSet(_at(10), const SpeedLimit.kmh(70), const SpeedLimit.kmh(50));
      expect(pending(), 1);
      c.noteCenter.limitReplaced(70);
      expect(pending(), 1);
    });
  });
}
