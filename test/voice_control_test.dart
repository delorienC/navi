import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/texts_test_call.dart';
import 'package:navi/texts_timed.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speech_listener.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_mic.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;
  late TestVoice voice;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = FakeSpeech();
    voice = TestVoice();
    now = DateTime(2026, 12, 21, 10);
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: voice,
      speech: speech,
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Future<void> drive() async {
    c.applyPosition(_start);
    await c.selectPlace(_goal);
    c.startNavigation();
    c.applyPosition(const LatLng(50.001, 10.0), speed: 14, accuracy: 5, heading: 0);
    expect(await c.mic.enable(), MicResult.on);
  }

  Future<void> say(String s) async {
    speech.say(s);
    await Future<void>.delayed(Duration.zero);
  }

  group('switching on and off', () {
    test('off at first; on listens and says so', () async {
      expect(c.mic.on, isFalse);
      expect(c.mic.state, MicState.off);
      expect(await c.mic.enable(), MicResult.on);
      expect(speech.listening, isTrue);
      expect(c.mic.state, MicState.listening);
      expect(voice.said, contains(MicTexts.onAnnouncement));
      speech.hearing(true);
      expect(c.mic.state, MicState.hearing);
      await c.mic.disable();
      expect(speech.listening, isFalse);
      expect(c.mic.state, MicState.off);
      expect(voice.said.last, MicTexts.offAnnouncement);
    });

    test('without permission it stays off and says why', () async {
      speech.result = ListenStart.denied;
      expect(await c.mic.enable(), MicResult.denied);
      expect(c.mic.on, isFalse);
      expect(c.mic.problem, MicTexts.deniedBanner);
    });

    test('no speech recognition on the phone', () async {
      speech.result = ListenStart.unavailable;
      expect(await c.mic.enable(), MicResult.unavailable);
      expect(c.mic.on, isFalse);
      expect(c.mic.problem, MicTexts.unavailable);
    });

    test('a failure of the listening switches it off with a notice', () async {
      await c.mic.enable();
      speech.fail();
      expect(c.mic.on, isFalse);
      expect(c.mic.problem, MicTexts.failedBanner);
    });

    test('the end of the navigation switches it off', () async {
      await drive();
      c.stopNavigation();
      await Future<void>.delayed(Duration.zero);
      expect(c.mic.on, isFalse);
      expect(speech.listening, isFalse);
    });
  });

  group('commands', () {
    test('Tempolimit 50 sets the limit and shows the banner', () async {
      await drive();
      await say('Tempolimit fünfzig');
      expect(c.limits.own.sign, 50);
      expect(c.mic.banner, 'Verstanden: Tempolimit 50');
    });

    test('a limit with hours inside them is set and shown with the hours', () async {
      await drive();
      await say('Tempo 80 Uhrzeit 6 bis 22');
      expect(c.limits.own.sign, 80);
      expect(c.limits.own.window, const TimeWindow(360, 1320));
      expect(c.mic.banner, 'Verstanden: 80, 6–22 Uhr');
      expect(c.limits.shownWindow, const TimeWindow(360, 1320));
    });

    test('outside the hours it is saved and says that it does not hold now', () async {
      await drive();
      await say('Tempo 80 Uhrzeit 22 bis 6');
      expect(c.limits.own.window, const TimeWindow(1320, 360));
      expect(c.mic.banner, TimedTexts.nowOffBanner(80, const TimeWindow(1320, 360)));
      expect(c.limits.shownWindow, isNull);
    });

    test('hours that are not understood save nothing and say so', () async {
      await drive();
      await say('Tempo 80 Uhrzeit 25 bis 30');
      expect(c.limits.own.active, isFalse);
      expect(c.mic.banner, TimedTexts.notHeardBanner);
    });

    test('"Uhrzeit 6 bis 22" after "Tempo" - "80" gives the limit its hours, no second stretch', () async {
      await drive();
      await say('Tempo');
      await say('80');
      expect(c.limits.own.window, isNull);
      now = now.add(const Duration(seconds: 8));
      await say('Uhrzeit 6 bis 22');
      expect(c.limits.own.sign, 80);
      expect(c.limits.own.window, const TimeWindow(360, 1320));
      expect(c.mic.banner, 'Verstanden: 80, 6–22 Uhr');
      c.limits.release();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final saved = await StorageService().ownTrails();
      expect(saved, hasLength(1));
      expect(saved.single.window, const TimeWindow(360, 1320));
    });

    test('the hours alone do nothing without a limit just said', () async {
      await drive();
      await say('Uhrzeit 6 bis 22');
      expect(c.limits.own.active, isFalse);
      await say('Tempolimit 60');
      await say('Stau'); // another input closes the wait
      now = now.add(const Duration(seconds: 5));
      await say('Uhrzeit 6 bis 22');
      expect(c.limits.own.window, isNull);
      await say('Tempolimit 70');
      now = now.add(const Duration(seconds: 25)); // too late
      await say('Uhrzeit 6 bis 22');
      expect(c.limits.own.sign, 70);
      expect(c.limits.own.window, isNull);
    });

    test('zurück takes back the limit and its late hours together', () async {
      await drive();
      await say('Tempolimit 60');
      now = now.add(const Duration(seconds: 10));
      await say('Tempo 80');
      now = now.add(const Duration(seconds: 5));
      await say('Uhrzeit 6 bis 22');
      expect(c.limits.own.window, isNotNull);
      now = now.add(const Duration(seconds: 5));
      await say('zurück');
      expect(c.limits.own.sign, 60);
      expect(c.limits.own.window, isNull);
    });

    test('the late hours also work with "minus 20 Meter"', () async {
      await drive();
      c.applyPosition(const LatLng(50.002, 10.0), speed: 14, accuracy: 5, heading: 0);
      await say('Tempo 80');
      await say('Uhrzeit 6 bis 22 minus 20 Meter');
      expect(c.limits.own.window, const TimeWindow(360, 1320));
      await say('Tempo 70');
      await say('Uhrzeit 22 bis 6');
      expect(c.limits.own.window, const TimeWindow(1320, 360));
    });

    test('zurück takes back the hours with the limit', () async {
      await drive();
      await say('Tempolimit 60');
      now = now.add(const Duration(seconds: 10));
      await say('Tempo 80 Uhrzeit 6 bis 22');
      expect(c.limits.own.sign, 80);
      await say('zurück');
      expect(c.limits.own.sign, 60);
      expect(c.limits.own.window, isNull);
    });

    test('the same value again keeps the limit (no toggle by voice)', () async {
      await drive();
      await say('Tempolimit 50');
      now = now.add(const Duration(seconds: 10));
      await say('Tempolimit 50');
      expect(c.limits.own.sign, 50);
    });

    test('Tempolimit Ende lifts, zurück brings the old value back', () async {
      await drive();
      await say('Tempolimit 50');
      await say('Tempolimit Ende');
      expect(c.limits.own.sign, 0);
      await say('zurück');
      expect(c.limits.own.sign, 50);
      expect(c.mic.banner, MicTexts.heardUndo);
      now = now.add(const Duration(seconds: 4));
      await say('zurück');
      expect(c.limits.own.active, isFalse);
    });

    test('Baustelle 70 makes roadworks with a limit, Baustelle Ende ends them', () async {
      await drive();
      await say('Baustelle 70');
      expect(c.reports.openRoadworks?.kmh, 70);
      expect(c.limits.own.sign, 70);
      await say('Baustelle Ende');
      expect(c.reports.openRoadworks, isNull);
      expect(c.reports.has(ReportKind.roadworks), isTrue); // stays on the map
      expect(c.limits.own.active, isFalse);
      expect(c.mic.banner, 'Verstanden: Baustelle Ende');
    });

    test('Baustelle without a limit leaves the own limit alone; zurück removes it', () async {
      await drive();
      await say('Tempolimit 30');
      await say('Baustelle');
      expect(c.reports.openRoadworks, isNotNull);
      expect(c.reports.openRoadworks!.kmh, isNull);
      expect(c.limits.own.sign, 30);
      await say('zurück');
      expect(c.reports.has(ReportKind.roadworks), isFalse);
      expect(c.limits.own.sign, 30);
    });

    test('Sperre and Stau are reported like the buttons', () async {
      await drive();
      await c.reporter.reportBlock(ReportKind.closure).then((_) {}); // warm up routing
      c.reports.clear();
      await say('Sperre');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(c.reports.has(ReportKind.closure), isTrue);
      expect(c.mic.banner, 'Verstanden: Sperre');
    });

    test('a limit that is no sign is refused', () async {
      await drive();
      await say('Tempolimit 55');
      expect(c.limits.own.active, isFalse);
      expect(c.mic.banner, MicTexts.rejectedLimit);
    });

    test('zurück with nothing to take back', () async {
      await drive();
      await say('zurück');
      expect(c.mic.banner, MicTexts.nothingToUndo);
    });

    test('no input is answered by the voice, every one with the banner', () async {
      await drive();
      await say('Spielemodus');
      final said = voice.said.length;
      for (final t in [
        'Tempo 70',
        'Tempo 80 Uhrzeit 6 bis 22',
        'Tempo 60 für 2 Kilometer',
        'Tempo 60 für 90 Kilometer',
        'Tempo 80 minus 20 Meter',
        'Tempolimit Ende',
        'Tempolimit 55',
        'Tempolimit fümpf',
        'Ortschaft',
        'Ortschaft Ende',
        'Baustelle 70',
        'Baustelle Ende',
        'Baustelle weg',
        'Baustelle in 20 Kilometern',
        'Schild Stopp',
        'Stoppschild weg',
        'Schild Stopp minus 900 Meter',
        'Kreisverkehr',
        'zurück',
      ]) {
        await say('hallo'); // no command: keeps the banner
        await say(t);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(c.mic.banner, isNotNull, reason: t);
        expect(voice.said.skip(said), isEmpty, reason: t);
        now = now.add(const Duration(seconds: 11));
      }
      await say('Testansage');
      expect(voice.said.skip(said), [TestCallTexts.positive]);
    });

    test('the banner goes after three seconds', () {
      fakeAsync((async) {
        c.mic.enable();
        async.flushMicrotasks();
        c.mic.handle('Tempolimit 50');
        async.flushMicrotasks();
        expect(c.mic.banner, isNotNull);
        async.elapse(const Duration(seconds: 3, milliseconds: 1));
        expect(c.mic.banner, isNull);
      });
    });

    test('talk is ignored: no change, no sound, no banner', () async {
      await drive();
      final said = voice.said.length;
      for (final t in [
        'hallo wie geht es dir',
        'da vorne ist ein Stau',
        'das Tempo ist heute hoch',
        'ich fuhr Tempo 40 heute',
      ]) {
        await say(t);
      }
      expect(c.limits.own.active, isFalse);
      expect(voice.said.length, said);
      expect(c.mic.banner, isNull);
    });

    test('the same sentence within three seconds counts once', () async {
      await drive();
      await say('Tempolimit 50');
      await say('Tempolimit 50'); // an echo: ignored
      await say('zurück'); // takes back the one input
      expect(c.limits.own.active, isFalse);
    });

    test('nothing happens while the microphone is off', () async {
      await drive();
      await c.mic.disable();
      await say('Tempolimit 50');
      expect(c.limits.own.active, isFalse);
    });
  });
}
