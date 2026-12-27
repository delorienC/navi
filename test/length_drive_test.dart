import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/texts_length.dart';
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
  void run(
    void Function(FakeAsync async, void Function(double) driveTo, void Function(String) say) body, {
    bool game = true,
    double from = 400,
    bool keep = false,
  }) {
    fakeAsync((async) {
      if (!keep) SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 22, 10);
      at = keep ? from - 300 : 0; // the free drive needs 10 s to begin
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

      driveTo(from);
      c.mic.enable();
      async.flushMicrotasks();
      if (game) say('Spielemodus');
      body(async, driveTo, say);
      c.dispose();
      async.elapse(const Duration(minutes: 5));
    });
  }

  double? left() => c.limits.limitLeft;
  int? shown() => c.limits.shownLimit;

  test('"Tempo 80 für 2 Kilometer" counts down and ends the limit by itself', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer');
      expect(shown(), 80);
      expect(left(), closeTo(2000, 5));
      expect(c.mic.banner, 'Verstanden: Tempo 80, 2 km');
      driveTo(1400);
      expect(left(), closeTo(1000, 30));
      driveTo(2380);
      expect(shown(), 80);
      driveTo(2440);
      expect(shown(), isNull);
      expect(left(), isNull);
      expect(c.limits.showsLiftSign, isFalse); // no notice that the metres are over
      expect(voice.said, hasLength(1)); // only "microphone on"
    });
  });

  test('"Tempo 30 für 50 Meter" in a town: after it the 50 is back, without a word', () {
    run(game: false, (async, driveTo, say) {
      say('Ortschaft');
      say('Tempo 30 für 50 Meter');
      expect(shown(), 30);
      final words = voice.said.length;
      driveTo(at + 80);
      expect(shown(), 50);
      expect(c.limits.showsLiftSign, isFalse);
      expect(c.mic.banner, isNull);
      expect(voice.said, hasLength(words));
    });
  });

  test('a name in two parts is one sign; the metres of a stop sign are a distance', () {
    run((async, driveTo, say) {
      say('Vorfahrt');
      say('Vorfahrt achten');
      expect(c.game.signs.single.kind, SignKind.giveWay);
      driveTo(at + 300);
      say('Stopp');
      expect(c.game.signs, hasLength(2));
      say('100 Meter');
      expect(c.game.signs.map((s) => s.kind), isNot(contains(SignKind.stop))); // waits until it is reached
      driveTo(at + 200);
      final stop = c.game.signs.singleWhere((s) => s.kind == SignKind.stop);
      expect(stop.length, isNull);
    });
  });

  test('a sign known already: the longer name takes no older input back', () {
    run((async, driveTo, say) {
      say('Vorfahrt');
      say('Kurve');
      say('Vorfahrt'); // already there
      say('Vorfahrt achten');
      expect({for (final s in c.game.signs) s.kind}, {SignKind.priority, SignKind.curve, SignKind.giveWay});
    });
  });

  test('the length alone right after, then the hours; "zurück" takes all back', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80');
      driveTo(500);
      say('2 Kilometer');
      expect(left(), closeTo(1900, 30)); // from where the limit was said
      say('Uhrzeit 6 bis 22');
      expect(c.limits.shownWindow, const TimeWindow(360, 1320));
      expect(left(), closeTo(1900, 30));
      say('zurück');
      expect(shown(), isNull);
      expect(left(), isNull);
    });
  });

  test('a length with nothing before it, or too late, changes nothing', () {
    run(game: false, (async, driveTo, say) {
      say('800 Meter');
      expect(voice.said, hasLength(1)); // only "microphone on"
      say('Tempo 80');
      now = now.add(const Duration(seconds: 30));
      say('800 Meter');
      expect(left(), isNull);
    });
  });

  test('a length outside 50 m to 20 km: the limit holds without one', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 30 Kilometer');
      expect(shown(), 80);
      expect(left(), isNull);
      expect(c.mic.banner, LengthTexts.badBanner);
    });
  });

  test('"minus 20 Meter": the sign stood earlier, less is left', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer minus 100 Meter');
      expect(left(), closeTo(1900, 25));
    });
  });

  test('"Tempo 80" in force, then with a length: counted from here; "zurück" drops the length', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80');
      driveTo(800);
      say('Tempo 80 für 1 Kilometer');
      expect(left(), closeTo(1000, 25));
      say('zurück');
      expect(shown(), 80);
      expect(left(), isNull);
    });
  });

  test('a new limit replaces the length; "zurück" brings limit and length back', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer');
      driveTo(600);
      say('Tempo 60');
      expect(left(), isNull);
      say('zurück');
      expect(shown(), 80);
      expect(left(), closeTo(1800, 30));
    });
  });

  test('a turn before the end ends the limit', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer');
      driveTo(800);
      void slow(LatLng p, double heading) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(p, speed: 8, accuracy: 5, heading: heading, time: now);
        async.elapse(const Duration(seconds: 1));
      }

      for (var i = 1; i <= 20; i++) {
        slow(_at(800 + i * 10), 0);
      }
      expect(shown(), 80);
      for (var i = 1; i <= 20; i++) {
        slow(LatLng(_at(1000).latitude, 10 + i * 10 * _metre * 1.556), 90);
      }
      expect(shown(), isNull);
      expect(left(), isNull);
    });
  });

  test('a restart of the app half way: the rest goes on', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer');
      driveTo(1400);
    });
    run(game: false, keep: true, from: 1700, (async, driveTo, say) {
      driveTo(1720);
      expect(shown(), 80);
      expect(left(), closeTo(680, 60));
      driveTo(2500);
      expect(shown(), isNull);
    });
  });

  test('the next pass: the saved limit holds as far again', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 1 Kilometer');
      driveTo(1500);
      expect(shown(), isNull);
    });
    run(game: false, keep: true, from: 100, (async, driveTo, say) {
      driveTo(440);
      expect(shown(), 80);
      expect(left(), closeTo(960, 40));
      driveTo(1360);
      expect(shown(), 80);
      driveTo(1440);
      expect(shown(), isNull);
    });
  });

  test('"Schild Wild 1,2 Kilometer" holds from the sign on and counts down', () {
    run((async, driveTo, say) {
      say('Schild Wild 1,2 Kilometer');
      expect(c.game.signs.single.length, 1200);
      expect(c.game.points, 1);
      expect(c.mic.banner, 'Verstanden: Wildwechsel, 1,2 km');
      driveTo(1000);
      final spot = c.game.spotsNear(_at(1000), 0).single;
      expect(spot.left, closeTo(600, 40));
      driveTo(1660);
      expect(c.game.spotsNear(_at(1660), 0), isEmpty);
    });
  });

  test('the length of a sign alone, also at a sign saved before; "zurück"', () {
    run((async, driveTo, say) {
      say('Schild Wild');
      say('800 Meter');
      expect(c.game.signs.single.length, 800);
      say('Schild Wild 1 Kilometer');
      expect(c.game.signs.single.length, 1000);
      expect(c.game.points, 1);
      say('zurück');
      expect(c.game.signs.single.length, 800);
      say('zurück');
      expect(c.game.signs, isEmpty);
    });
  });

  test('a saved sign holds again on the next pass, not the other way round', () {
    run((async, driveTo, say) {
      say('Schild Wild 500 Meter');
    });
    run(game: false, keep: true, from: 100, (async, driveTo, say) {
      expect(c.game.spotsNear(_at(100), 0).single.left, isNull); // ahead: the distance
      driveTo(440);
      expect(c.game.spotsNear(_at(440), 0).single.left, closeTo(460, 40));
      driveTo(960);
      expect(c.game.spotsNear(_at(960), 0), isEmpty);
    });
  });

  test('pauses: "Tempo", the number with the length; the length before the hours', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo');
      say('80 für 2 Kilometer');
      expect(left(), closeTo(2000, 5));
      say('Tempo 60');
      say('800 Meter');
      say('Uhrzeit 6 bis 22');
      expect(c.limits.shownWindow, const TimeWindow(360, 1320));
      expect(left(), closeTo(800, 5));
    });
  });

  test('a limit with hours and a length in one sentence', () {
    run(game: false, (async, driveTo, say) {
      say('Tempo 80 für 2 Kilometer Uhrzeit 6 bis 22');
      expect(left(), closeTo(2000, 5));
      expect(c.mic.banner, 'Verstanden: Tempo 80, 6–22 Uhr, 2 km');
    });
  });
}
