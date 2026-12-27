import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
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

  test('"Schild" - pause - "Ampel" is the warning sign; "Ampel" alone the lights', () {
    run((async, driveTo, say) {
      say('Schild');
      say('Ampel');
      expect(c.game.signs.single.kind, SignKind.trafficLight);
      driveTo(700);
      say('Ampel');
      expect(c.game.signs.last.kind, SignKind.trafficLightHere);
      expect(c.mic.banner, 'Verstanden: Ampel');
    });
  });

  test('a sign lies where the driver began to speak, not where the car is by then', () {
    run((async, driveTo, say) {
      double north(LatLng p) => (p.latitude - 50) / _metre;
      driveTo(700);
      speech.hearing(true);
      driveTo(760);
      speech.say('Schild Ampel, Vorfahrtsstraße');
      async.flushMicrotasks();
      for (final sign in c.game.signs) {
        expect(north(sign.at), closeTo(700, 2));
      }
      speech.hearing(false);

      // "Schild", a pause, "Stopp": from the first word on.
      driveTo(1000);
      speech.hearing(true);
      driveTo(1020);
      speech.say('Schild');
      speech.hearing(false);
      driveTo(1060);
      speech.hearing(true);
      speech.say('Stopp');
      async.flushMicrotasks();
      expect(c.game.signs.last.kind, SignKind.stop);
      expect(north(c.game.signs.last.at), closeTo(1000, 2));
    });
  });

  test('said again, the last "minus" counts for all signs of the sentence and their length', () {
    run((async, driveTo, say) {
      double north(LatLng p) => (p.latitude - 50) / _metre;
      driveTo(700);
      say('Ampel, Vorfahrtsstraße');
      say('minus 50m');
      driveTo(760);
      say('minus 100m');
      expect(c.game.signs, hasLength(2));
      for (final sign in c.game.signs) {
        expect(north(sign.at), closeTo(600, 3));
      }
      driveTo(1000);
      say('Schild Wild 800 Meter');
      say('minus 100 Meter');
      expect(c.game.spotsNear(c.me!, 0).firstWhere((s) => s.left != null).left, closeTo(700, 5));
      say('minus 40 Meter');
      expect(c.game.spotsNear(c.me!, 0).firstWhere((s) => s.left != null).left, closeTo(760, 5));
    });
  });

  test('"Ampel weg" takes the lights, without them the warning sign', () {
    run((async, driveTo, say) {
      say('Schild Ampel');
      say('Ampel');
      say('Ampel weg');
      expect(c.game.signs, hasLength(2), reason: 'just said: "zurück" takes it');
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      say('Ampel weg');
      expect(c.game.signs.single.kind, SignKind.trafficLight);
      expect(c.mic.banner, 'Ampel entfernt');
      say('Korrektur Ampel löschen');
      expect(c.game.signs, isEmpty);
      expect(c.mic.banner, 'Ampelwarnung entfernt');
    });
  });

  // North to 1000 m, a bend of 90 degrees with a radius of 60 m, then east.
  const radius = 60.0, bend = radius * pi / 2, start = 1000.0;
  const east = _metre / 0.6428; // degrees of longitude per metre at 50 N
  LatLng road(double s) {
    if (s <= start) return _at(s);
    final a = min(s - start, bend) / radius, straight = max(0.0, s - start - bend);
    return LatLng(_at(start + radius * sin(a)).latitude, 10 + (radius * (1 - cos(a)) + straight) * east);
  }

  double heading(double s) => (min(max(s - start, 0), bend) / bend) * 90;

  void along(FakeAsync async, double from, double to) {
    for (var s = from; s <= to; s += 10) {
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(road(s), speed: 10, accuracy: 5, heading: heading(s), time: now);
      async.elapse(const Duration(seconds: 1));
    }
  }

  for (final back in const [50, 100]) {
    test('on a bend, "Ampel minus $back Meter" lies on the road $back m behind and shows next time', () {
      // Said 30 m after the bend: the place is in the bend or before it.
      const said = start + bend + 30;
      run((async, driveTo, say) {
        driveTo(980);
        along(async, 990, said);
        say('Ampel minus $back Meter');
        final sign = c.game.signs.single;
        final place = road(said.floorToDouble() - (said - 990) % 10 - back);
        expect(distanceMeters(sign.at, place), lessThan(6));
        expect(sign.bearing, closeTo(heading(said - back), 15));
        final placed = c.mic.placed!;
        expect(placed.name, 'Ampel');
        expect(placed.meters, back);
        expect(placed.kinds, [SignKind.trafficLightHere]);
        expect(placed.behind(c.me!), closeTo(back * 0.95, 12));
        expect(c.mic.banner, 'Eingetragen: Ampel, $back Meter weiter hinten');
        async.elapse(VoiceControl.placedFor);
        expect(c.mic.placed, isNull);
      });
      run(game: false, keep: true, from: 700, (async, driveTo, say) {
        final spot = c.game.spotsNear(road(said - back - 40), heading(said - back - 40)).single;
        expect(spot.signs.single.kind, SignKind.trafficLightHere);
        expect(spot.behind, isFalse);
      });
    });

    test('on a bend, "Tempo 60 minus $back Meter" begins $back m behind and holds again next time', () {
      const said = start + bend + 30;
      late LatLng place;
      run(game: false, (async, driveTo, say) {
        driveTo(980);
        along(async, 990, said);
        place = road(990 + ((said - 990) ~/ 10) * 10.0 - back);
        say('Tempo 60 minus $back Meter');
        expect(distanceMeters(c.limits.ownStart!, place), lessThan(6));
        expect(c.mic.placed!.name, 'Tempo 60');
        expect(c.mic.placed!.kmh, 60);
        along(async, said + 10, said + 300);
        say('Tempolimit Ende');
        // The next drive comes later: nothing is taken up as "still in force".
        StorageService().clearOwnLimit();
        async.flushMicrotasks();
      });
      run(game: false, keep: true, from: 700, (async, driveTo, say) {
        driveTo(940);
        along(async, 950, said - back - 40);
        expect(c.limits.shownLimit, isNull);
        along(async, said - back - 30, said - back + 20);
        expect(c.limits.shownLimit, 60);
        along(async, said - back + 30, said + 150);
        expect(c.limits.shownLimit, 60);
      });
    });
  }

  test('"minus 50 Meter" said after a limit shows where it lies now', () {
    run(game: false, (async, driveTo, say) {
      driveTo(800);
      say('Tempo 70');
      say('minus 50 Meter');
      expect(c.mic.placed!.name, 'Tempo 70');
      expect(distanceMeters(c.mic.placed!.at, _at(750)), lessThan(6));
    });
  });
}
