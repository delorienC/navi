import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speech_listener.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/logic/test_call_run.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/texts_mic.dart';
import 'package:navi/texts_test_call.dart';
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
      overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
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

  Future<void> say(String s, {List<String> alternates = const []}) async {
    speech.say(s, alternates: alternates);
    await Future<void>.delayed(Duration.zero);
  }

  group('the echo guard does not make the microphone deaf', () {
    test('"Tempolimit 50" counts during a long turn announcement', () async {
      await drive();
      voice.say('In dreihundert Metern links abbiegen auf die Hauptstraße und dann dem Straßenverlauf folgen');
      await say('Tempolimit 50');
      expect(c.limits.own.sign, 50);
    });

    test('the own confirmation does not count again, another value right after does', () async {
      await drive();
      await say('Tempolimit 50');
      expect(voice.said.last, 'Tempolimit 50 gespeichert');
      c.limits.release();
      await say('Tempolimit 50'); // what Navi just said: echo
      expect(c.limits.own.active, isFalse);
      await say('Tempolimit 60');
      expect(c.limits.own.sign, 60);
    });
  });

  group('alternatives of the recogniser', () {
    test('the first alternative that is a command counts when the sentence is none', () async {
      await drive();
      await say('Tempolimit fümpf', alternates: ['Tempo limit fünf nicht', 'Tempolimit 50', 'Tempolimit 60']);
      expect(c.limits.own.sign, 50);
    });

    test('alternatives are not looked at when the sentence is no talk about commands', () async {
      await drive();
      await say('wie geht es dir', alternates: ['Tempolimit 50']);
      expect(c.limits.own.active, isFalse);
    });

    test('the sentence itself wins over alternatives', () async {
      await drive();
      await say('Tempolimit 70', alternates: ['Tempolimit 50']);
      expect(c.limits.own.sign, 70);
    });
  });

  group('command word without a number', () {
    test('says so once in a while, not at ordinary talk', () async {
      await drive();
      await say('Tempolimit');
      expect(voice.said.where((t) => t == MicTexts.numberNotHeardSpoken), hasLength(1));
      expect(c.mic.banner, MicTexts.numberNotHeardBanner);
      await say('Tempolimit bitte'); // within ten seconds: not again
      expect(voice.said.where((t) => t == MicTexts.numberNotHeardSpoken), hasLength(1));
      now = now.add(const Duration(seconds: 11));
      await say('Tempolimit fümpf');
      expect(voice.said.where((t) => t == MicTexts.numberNotHeardSpoken), hasLength(2));
    });

    test('no hint at normal talk', () async {
      await drive();
      for (final t in ['das Tempo ist heute hoch', 'ich fuhr Tempo 40 heute', 'wie geht es dir']) {
        await say(t);
      }
      expect(voice.said.where((t) => t == MicTexts.numberNotHeardSpoken), isEmpty);
    });

    test('the spoken hint is no command', () {
      expect(parseVoiceCommand(MicTexts.numberNotHeardSpoken), isNull);
      expect(parseVoiceCommand(MicTexts.numberNotHeardBanner), isNull);
    });
  });

  group('test announcement', () {
    test('"Testansage" and its forms are answered positive, nothing is set', () async {
      await drive();
      for (final t in ['Testansage', 'Test Ansage', 'Testdurchsage', 'Testansagen']) {
        voice.said.clear();
        now = now.add(const Duration(seconds: 20)); // the echo of the last answer is over
        await say(t);
        expect(voice.said, [TestCallTexts.positive], reason: t);
        expect(c.mic.banner, TestCallTexts.positive);
      }
      expect(c.limits.own.active, isFalse);
      expect(c.reports.all, isEmpty);
    });

    test('heard unclearly: negative', () async {
      await drive();
      await say('Ansage');
      expect(voice.said.last, TestCallTexts.negative);
      expect(c.mic.problem, TestCallTexts.negative);
    });

    test('the answer is not taken for a new test (echo)', () async {
      await drive();
      await say('Testansage');
      await say('Testansage'); // what the recogniser hears of the answer
      expect(voice.said.where((t) => t == TestCallTexts.positive), hasLength(1));
    });

    test('normal talk starts nothing', () async {
      await drive();
      await say('das war eine gute Ansage heute');
      await say('Testansage positiv');
      expect(voice.said.where((t) => t.startsWith('Testansage')), isEmpty);
    });

    test('sound off: only the banner', () async {
      await drive();
      c.toggleVoice();
      c.toggleVoice();
      expect(c.voiceLevel, VoiceLevel.off);
      voice.said.clear();
      await say('Testansage');
      expect(voice.said, isEmpty);
      expect(c.mic.banner, TestCallTexts.positive);
    });

    test('the parser: only the word alone, the answers are no test', () {
      expect(parseVoiceCommand('Testansage'), const TestCall());
      expect(parseVoiceCommand('Ansage'), const TestCall(false));
      expect(parseVoiceCommand('Test an'), const TestCall(false));
      expect(parseVoiceCommand(TestCallTexts.positive), isNull);
      expect(parseVoiceCommand(TestCallTexts.negative), isNull);
      expect(parseVoiceCommand(TestCallTexts.waiting), isNull);
    });

    test('the button: heard in time is positive, the microphone goes off again', () {
      fakeAsync((async) {
        c.mic.startTestCall();
        async.flushMicrotasks();
        expect(c.mic.on, isTrue);
        expect(c.mic.testRun.state, TestCallState.waiting);
        expect(voice.said, isEmpty); // not even "Mikrofon an"
        async.elapse(const Duration(seconds: 5));
        c.mic.handle('Testansage');
        async.flushMicrotasks();
        expect(c.mic.testRun.state, TestCallState.positive);
        expect(voice.said.last, TestCallTexts.positive);
        expect(c.mic.on, isFalse);
        async.elapse(const Duration(seconds: 10));
        expect(c.mic.testRun.state, TestCallState.positive); // the timer is gone
      });
    });

    test('the button: nothing heard in eight seconds is negative', () {
      fakeAsync((async) {
        c.mic.startTestCall();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 7));
        expect(c.mic.testRun.state, TestCallState.waiting);
        async.elapse(const Duration(seconds: 2));
        expect(c.mic.testRun.state, TestCallState.negative);
        expect(voice.said.last, TestCallTexts.negative);
        expect(c.mic.on, isFalse);
      });
    });

    test('the button while the microphone is on: it stays on, other commands wait', () {
      fakeAsync((async) {
        c.mic.enable();
        async.flushMicrotasks();
        c.mic.startTestCall();
        async.flushMicrotasks();
        c.mic.handle('Stau');
        async.flushMicrotasks();
        expect(c.reports.has(ReportKind.jam), isFalse);
        c.mic.handle('Testansage');
        async.flushMicrotasks();
        expect(c.mic.testRun.state, TestCallState.positive);
        expect(c.mic.on, isTrue);
      });
    });

    test('without permission the test does not start', () async {
      speech.result = ListenStart.denied;
      await c.mic.startTestCall();
      expect(c.mic.testRun.state, TestCallState.idle);
      expect(c.mic.problem, MicTexts.deniedBanner);
    });
  });
}
