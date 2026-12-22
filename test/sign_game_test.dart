import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/back_track.dart';
import 'package:navi/logic/game/sign_game.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_game.dart';
import 'package:navi/texts_mic.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10);

/// A voice that is busy on demand.
class _Voice extends TestVoice {
  bool busy = false;
  @override
  bool get speaking => busy;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NaviController c;
  late FakeSpeech speech;
  late _Voice voice;
  late DateTime now;
  var at = 0.0;

  /// A free drive north with the microphone on; [game]: with the game on.
  void run(void Function(FakeAsync async, void Function(double) driveTo, void Function(String) say) body,
      {bool game = true}) {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 22, 10);
      at = 0;
      speech = FakeSpeech();
      voice = _Voice();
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
      void driveTo(double m) {
        while (at < m) {
          at += 20;
          now = now.add(const Duration(seconds: 1));
          c.applyPosition(_at(at), speed: 20, accuracy: 5, heading: 0, time: now);
          async.elapse(const Duration(seconds: 1));
        }
      }

      void say(String s) {
        now = now.add(const Duration(seconds: 4));
        speech.say(s);
        async.flushMicrotasks();
      }

      driveTo(400);
      c.mic.enable();
      async.flushMicrotasks();
      if (game) say('Spielemodus');
      body(async, driveTo, say);
      c.dispose();
      async.elapse(const Duration(minutes: 5));
    });
  }

  double north(LatLng p) => distanceMeters(_at(0), p);

  test('"back from a place" also holds between two positions', () {
    final track = BackTrack();
    for (var i = 0; i <= 10; i++) {
      track.add(_at(i * 20.0), DateTime(2026).add(Duration(seconds: i)));
    }
    expect(north(track.before(_at(150), 20)!.at), closeTo(130, 0.5));
    expect(track.drivenSince(_at(150)), closeTo(50, 0.5));
  });

  test('off: signs do nothing, the app is as before', () {
    run(game: false, (async, driveTo, say) {
      final before = voice.said.length;
      say('Stoppschild');
      say('Korrektur Vorfahrt löschen');
      expect(voice.said, hasLength(before));
      expect(c.game.signs, isEmpty);
      say('Tempo 50');
      expect(c.game.points, 0);
      expect(c.game.spotsNear(_at(400), 0), isEmpty);
    });
  });

  test('"Spielemodus" and "Spielemodus aus" switch by voice, with a banner and without a word', () {
    run(game: false, (async, driveTo, say) {
      final before = voice.said.length;
      say('Spielemodus');
      expect(c.game.on, isTrue);
      expect(c.mic.banner, GameTexts.onBanner);
      say('Spielemodus aus');
      expect(c.game.on, isFalse);
      expect(c.mic.banner, GameTexts.offBanner);
      expect(voice.said, hasLength(before));
    });
  });

  test('two signs at one place: saved with place and direction, two points, kept on the phone', () {
    run((async, driveTo, say) {
      say('Schild Ampel, Vorfahrtsstraße');
      expect(c.game.signs.map((s) => s.kind), [SignKind.trafficLight, SignKind.priorityRoad]);
      expect(north(c.game.signs.first.at), closeTo(400, 3));
      expect(c.game.signs.first.bearing, 0);
      expect(c.game.points, 2);
      expect(voice.said.last, 'Ampelwarnung und Vorfahrtsstraße gespeichert');
      expect(c.mic.banner, 'Verstanden: Ampel voraus, Vorfahrtsstraße');
      final again = SignGame(storage: StorageService(), now: () => now)..load();
      async.flushMicrotasks();
      expect(again.on, isTrue);
      expect(again.points, 2);
      expect(again.signs.map((s) => s.kind), [SignKind.trafficLight, SignKind.priorityRoad]);
      again.dispose();
    });
  });

  test('the same sign at the same place counts once; farther on and the other way it counts', () {
    run((async, driveTo, say) {
      say('Stoppschild');
      driveTo(440);
      say('Schild Stopp');
      expect(voice.said.last, GameTexts.already);
      expect(c.game.points, 1);
      expect(c.game.signs, hasLength(1));
      driveTo(600);
      say('Stoppschild');
      expect(c.game.points, 2);
      c.applyPosition(_at(600), speed: 20, accuracy: 5, heading: 180, time: now);
      say('Schild Stop');
      expect(c.game.points, 3);
    });
  });

  test('a correction deletes the nearest matching sign and gives a point; "zurück" undoes both', () {
    run((async, driveTo, say) {
      say('Vorfahrtsstraßenschild');
      driveTo(500);
      say('Vorfahrtsschild');
      driveTo(520);
      say('Korrektur, Vorfahrt löschen');
      expect(c.game.signs.map((s) => s.kind), [SignKind.priorityRoad]);
      expect(c.game.points, 3);
      expect(voice.said.last, 'Vorfahrt gelöscht');
      say('Zurück');
      expect(c.game.signs, hasLength(2));
      expect(c.game.points, 2);
      expect(c.mic.banner, GameTexts.undoneBanner);
      say('Zurück');
      expect(c.game.signs.map((s) => s.kind), [SignKind.priorityRoad]);
      expect(c.game.points, 1);
      say('Ampelschild weg');
      expect(voice.said.last, 'Nichts gefunden');
      expect(c.mic.banner, 'Nichts gespeichert: Ampel voraus');
      expect(c.game.points, 1);
    });
  });

  test('"minus 50 Meter" with the sign, and "minus 20 Meter" after it', () {
    run((async, driveTo, say) {
      driveTo(600);
      say('Stoppschild minus 50 Meter');
      expect(north(c.game.signs.single.at), closeTo(550, 3));
      expect(voice.said.last, 'Stopp gespeichert, 50 Meter weiter hinten');
      final said = voice.said.length;
      say('minus 20 Meter');
      expect(north(c.game.signs.single.at), closeTo(530, 3));
      expect(voice.said.skip(said), ['Stopp gespeichert, 20 Meter weiter hinten']);
      now = now.add(const Duration(minutes: 3));
      say('minus 20 Meter');
      expect(north(c.game.signs.single.at), closeTo(530, 3));
      expect(voice.said, hasLength(said + 1));
    });
  });

  test('every kind of sign goes back with "minus", in the same sentence and alone after it', () {
    run((async, driveTo, say) {
      var x = 400.0;
      for (final kind in SignKind.values) {
        x += 600;
        driveTo(x);
        final phrase = kind.bare ? kind.words.first : '${kind.words.first} Schild';
        say('$phrase minus 90 Meter');
        final sign = c.game.signs.last;
        expect(sign.kind, kind, reason: phrase);
        expect(north(sign.at), closeTo(x - 90, 3), reason: phrase);
        expect(voice.said.last, GameTexts.moved([kind.said], 90));
        say('minus 30 Meter');
        expect(north(c.game.signs.last.at), closeTo(x - 120, 3), reason: phrase);
        expect(c.game.signs.last.kind, kind);
      }
      expect(c.game.signs, hasLength(SignKind.values.length));
    });
  });

  test('"minus" takes 1 to 500 metres; more is said to be too far', () {
    run((async, driveTo, say) {
      driveTo(1000);
      say('Stoppschild minus 500 Meter');
      expect(north(c.game.signs.single.at), closeTo(500, 3));
      say('minus 1 Meter');
      expect(north(c.game.signs.single.at), closeTo(499, 3));
      say('Ampelschild minus 501 Meter');
      expect(voice.said.last, GameTexts.tooFarSpoken);
      expect(c.mic.banner, GameTexts.tooFarBanner);
      expect(c.game.signs, hasLength(1));
      say('minus 900 Meter');
      expect(voice.said.last, GameTexts.tooFarSpoken);
      expect(north(c.game.signs.single.at), closeTo(499, 3));
    });
  });

  test('"minus" after a sign that was already there or a correction moves nothing else', () {
    run((async, driveTo, say) {
      say('Tempo 60');
      say('Stoppschild');
      driveTo(440);
      say('Stoppschild');
      say('minus 20 Meter');
      say('Stoppschild weg');
      say('minus 20 Meter');
      expect(north(c.limits.marks.single.at), closeTo(400, 3));
      expect(c.game.signs, isEmpty);
    });
  });

  test('the digital display counts without "Schild", keeps no value and is said with another word', () {
    run((async, driveTo, say) {
      say('Digitale Anzeige');
      expect(c.game.signs.single.kind, SignKind.digitalSign);
      expect(voice.said.last, 'Anzeigetafel gespeichert');
      expect(c.mic.banner, 'Verstanden: Digitale Anzeige');
      driveTo(700);
      say('Digitale Anzeige Tempo 80');
      expect(c.game.signs, hasLength(2));
      expect(c.limits.own.active, isFalse);
      expect(c.limits.marks, isEmpty);
    });
  });

  test('a limit after a sign: "minus 20 Meter" moves the limit, not the sign', () {
    run((async, driveTo, say) {
      say('Stoppschild');
      driveTo(700);
      say('Tempo 60');
      driveTo(740);
      say('minus 20 Meter');
      expect(north(c.game.signs.single.at), closeTo(400, 3));
      expect(north(c.limits.marks.single.at), closeTo(680, 3));
    });
  });

  test('limit, town and roadworks give a point once per place; "zurück" takes it away', () {
    run((async, driveTo, say) {
      say('Tempo 60');
      say('Tempo 60');
      expect(c.game.points, 1);
      expect(voice.said.last, MicTexts.saved('Tempolimit 60'));
      say('Ortschaft');
      say('Baustelle 30');
      say('Baustelle Ende');
      say('Tempolimit Ende');
      expect(c.game.points, 5);
      say('Zurück');
      expect(c.game.points, 4);
      driveTo(700);
      say('Tempo 80 minus 50 Meter');
      expect(c.game.points, 5);
      say('Stau');
      expect(c.game.points, 5);
    });
  });

  test('while Navi speaks a warning, the confirmation stays silent', () {
    run((async, driveTo, say) {
      voice.busy = true;
      final said = voice.said.length;
      say('Stoppschild');
      expect(voice.said, hasLength(said));
      expect(c.mic.banner, 'Verstanden: Stopp');
      expect(c.game.points, 1);
    });
  });

  group('"Schild" first, the name after a pause', () {
    test('the microphone waits and takes the bare name, also several and with "minus"', () {
      run((async, driveTo, say) {
        driveTo(600);
        say('Schild');
        expect(c.mic.state, MicState.hearing);
        say('Vorfahrt');
        expect(c.game.signs.single.kind, SignKind.priority);
        expect(c.mic.state, MicState.listening);
        driveTo(1200);
        say('Verkehrsschild');
        say('rechts vor links minus 40 Meter');
        expect(c.game.signs.last.kind, SignKind.rightBeforeLeft);
        expect(north(c.game.signs.last.at), closeTo(1160, 3));
        driveTo(1800);
        say('Schild');
        say('Ampel, Stopp');
        expect(c.game.signs.map((s) => s.kind).skip(2), [SignKind.trafficLight, SignKind.stop]);
      });
    });

    test('talk in between changes nothing; a full command runs and ends the wait', () {
      run((async, driveTo, say) {
        final before = voice.said.length;
        say('Schild');
        say('wie spät ist es');
        expect(voice.said, hasLength(before));
        expect(c.mic.state, MicState.hearing);
        say('Tempo 60');
        expect(c.limits.own.sign, 60);
        expect(c.mic.state, MicState.listening);
        say('Stopp');
        expect(c.game.signs, isEmpty);
      });
    });

    test('after six seconds nothing is said and a bare name counts no more', () {
      run((async, driveTo, say) {
        final before = voice.said.length;
        say('Schild');
        async.elapse(const Duration(seconds: 7));
        expect(c.mic.state, MicState.listening);
        say('Vorfahrt');
        expect(voice.said, hasLength(before));
        expect(c.game.signs, isEmpty);
      });
    });

    test('a bare name without "Schild" never counts; with the game off nothing waits', () {
      run((async, driveTo, say) {
        say('Vorfahrt');
        say('rechts vor links');
        expect(c.game.signs, isEmpty);
        say('Spielemodus aus');
        say('Schild');
        expect(c.mic.state, MicState.listening);
        say('Vorfahrt');
        expect(c.game.signs, isEmpty);
      });
    });
  });

  group('at the end of the trip', () {
    test('the end button of the free drive says the points and keeps them for the window', () {
      run((async, driveTo, say) {
        say('Stoppschild');
        say('Tempo 60');
        say('Stoppschild weg');
        c.free.end();
        async.flushMicrotasks();
        expect(voice.said.last, 'Du hast heute 3 Punkte gemacht');
        expect(c.game.tripScore, (signs: 2, corrections: 1, today: 3));
        c.game.dismissTripScore();
        expect(c.game.tripScore, isNull);
        final said = voice.said.length;
        c.game.endTrip();
        expect(voice.said, hasLength(said), reason: 'nothing new on this trip');
      });
    });

    test('ending the navigation says it too', () {
      run((async, driveTo, say) {
        say('Stoppschild');
        c.stopNavigation();
        async.flushMicrotasks();
        expect(voice.said.last, 'Du hast heute 1 Punkt gemacht');
      });
    });

    test('with only warnings nothing is said, the window still comes', () {
      run((async, driveTo, say) {
        say('Stoppschild');
        voice.level = VoiceLevel.warningsOnly;
        final said = voice.said.length;
        c.free.end();
        expect(voice.said, hasLength(said));
        expect(c.game.tripScore?.today, 1);
      });
    });

    test('without points there is no window and no word', () {
      run((async, driveTo, say) {
        final said = voice.said.length;
        c.free.end();
        expect(voice.said, hasLength(said));
        expect(c.game.tripScore, isNull);
      });
    });
  });

  test('a new day starts at zero', () {
    run((async, driveTo, say) {
      say('Stoppschild');
      now = now.add(const Duration(days: 1));
      expect(c.game.points, 0);
      driveTo(900);
      say('Stoppschild');
      expect(c.game.points, 1);
    });
  });

  test('the column shows the places ahead within reach and shortly behind, the traffic light first', () {
    run((async, driveTo, say) {
      say('Schild Vorfahrtsstraße, Ampel');
      driveTo(700);
      say('Stoppschild');
      List<List<SignKind>> spots(double m, {double heading = 0, bool town = false}) => [
            for (final p in c.game.spotsNear(_at(m), heading, inTown: town)) [for (final s in p.signs) s.kind],
          ];
      expect(spots(0), [
        [SignKind.trafficLightHere, SignKind.priorityRoad]
      ]);
      expect(spots(250), [
        [SignKind.trafficLightHere, SignKind.priorityRoad],
        [SignKind.stop]
      ]);
      expect(spots(0, town: true), isEmpty);
      expect(spots(480), [
        [SignKind.trafficLightHere, SignKind.priorityRoad],
        [SignKind.stop]
      ], reason: '80 m behind the first place');
      expect(spots(550), [
        [SignKind.stop]
      ]);
      expect(spots(250, heading: 180), isEmpty, reason: 'other direction');
    });
  });

}
