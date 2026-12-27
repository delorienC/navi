import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/back_track.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the words', () {
    test('"minus 20 Meter" in the forms the recogniser writes', () {
      const want = SetBack(SetLimit(80), 20);
      for (final t in [
        'Tempo 80 minus 20 Meter',
        'Tempo 80 - 20 m',
        'Tempo 80-20 Meter',
        'Tempolimit achtzig minus zwanzig Meter',
        'Tempo 80 minus 20',
        'da war Tempo 80 minus 20 Metern',
      ]) {
        expect(parseVoiceCommand(t), want, reason: t);
      }
      expect(parseVoiceCommand('Ortschaft minus 50 Meter'), const SetBack(StartTown(), 50));
      expect(parseVoiceCommand('Ortschaft Ende minus 100 Meter'), const SetBack(EndTown(), 100));
      expect(parseVoiceCommand('Tempolimit Ende minus 20 Meter'), const SetBack(LiftLimit(), 20));
      expect(parseVoiceCommand('minus 20 Meter'), const SetBack(null, 20));
    });

    test('what is no such command stays what it was', () {
      expect(parseVoiceCommand('Tempolimit - 50'), const SetLimit(50));
      expect(parseVoiceCommand('Tempolimit-50'), const SetLimit(50));
      for (final t in [
        'minus 20',
        'heute minus 5 Grad',
        'Stau minus 20 Meter',
        'Tempo 80 minus',
        '80 gespeichert, 20 Meter weiter hinten',
        '50 gilt, 20 Meter hinter dir',
        'Ende gespeichert, 20 Meter hinter dir',
        'Eingetragen: Tempo 80, 20 Meter weiter hinten',
        'Eingetragen: Ortschaft Ende, 20 Meter hinter dir',
      ]) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });

    test('a pause inside the sentence does not cut it', () {
      final c = SentenceCollector();
      c.result('Tempo 80 minus', isFinal: false);
      c.settled();
      c.result('Tempo 80 minus 20 Meter', isFinal: false);
      expect(c.settled(), 'Tempo 80 minus 20 Meter');
    });
  });

  test('the way just driven: back from now, from a time and from a place, along a bend', () {
    final t = BackTrack();
    final t0 = DateTime(2026);
    for (var i = 0; i <= 10; i++) {
      t.add(
        i <= 5 ? _at(i * 20.0) : LatLng(_at(100).latitude, 10 + (i - 5) * 20 * _metre / 0.6428),
        t0.add(Duration(seconds: i)),
      );
    }
    expect(distanceMeters(t.back(150)!.at, _at(50)), lessThan(2));
    expect(distanceMeters(t.back(20, time: t0.add(const Duration(seconds: 4)))!.at, _at(60)), lessThan(2));
    expect(t.back(20, time: t0.add(const Duration(seconds: 4)))!.driven, closeTo(140, 2));
    expect(distanceMeters(t.before(_at(80), 30)!.at, _at(50)), lessThan(2));
    expect(t.back(5000)!.at, _at(0), reason: 'not further than known');
  });

  group('in a free drive', () {
    late NaviController c;
    late FakeSpeech speech;
    late TestVoice voice;
    late DateTime now;
    var at = 0.0;

    void run(void Function(FakeAsync async, void Function(double) driveTo, void Function(String) say) body) {
      fakeAsync((async) {
        SharedPreferences.setMockInitialValues({});
        now = DateTime(2026, 12, 22, 10);
        at = 0;
        speech = FakeSpeech();
        voice = TestVoice();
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
            client: MockClient((_) async => jsonResponse({'elements': []})),
            wait: (_) async {},
          ),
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

        driveTo(400);
        expect(c.free.active, isTrue);
        c.mic.enable();
        async.flushMicrotasks();
        body(async, driveTo, (s) {
          speech.say(s);
          async.flushMicrotasks();
        });
        c.dispose();
        async.elapse(const Duration(minutes: 5));
      });
    }

    double startOf(int kmh) => distanceMeters(_at(0), c.limits.marks.firstWhere((m) => m.kmh == kmh).at);

    test('"Tempo 80 minus 50 Meter" begins 50 m before the place where the driver began to speak', () {
      run((async, driveTo, say) {
        speech.hearing(true); // at 400 m
        driveTo(440);
        say('Tempo 80 minus 50 Meter');
        expect(c.limits.own.sign, 80);
        expect(startOf(80), closeTo(350, 3));
        expect(c.mic.banner, 'Eingetragen: Tempo 80, 50 Meter weiter hinten');
      });
    });

    test('the limit before it ends where the new one begins', () {
      run((async, driveTo, say) {
        say('Tempo 60');
        driveTo(700);
        say('Tempo 80 minus 100 Meter');
        driveTo(900);
        late final List<dynamic> trails;
        StorageService().ownTrails().then((t) => trails = t);
        async.flushMicrotasks();
        final sixty = trails.single;
        expect(distanceMeters(_at(0), sixty.to), closeTo(600, 3));
        expect(sixty.path.every((LatLng p) => distanceMeters(_at(0), p) <= 603), isTrue);
      });
    });

    test('the same limit said again only moves its beginning; "minus 20 Meter" alone too', () {
      run((async, driveTo, say) {
        say('Tempo 60');
        driveTo(700);
        say('Tempo 80');
        driveTo(740);
        say('Tempo 80 minus 100 Meter');
        expect(c.limits.own.sign, 80);
        expect(startOf(80), closeTo(640, 3));
        expect(c.limits.marks.where((m) => m.kmh == 80), hasLength(1));
        now = now.add(const Duration(seconds: 10));
        say('minus 20 Meter');
        expect(startOf(80), closeTo(720, 3), reason: 'the last number counts, from where it was said');
        late final List<dynamic> trails;
        StorageService().ownTrails().then((t) => trails = t);
        async.flushMicrotasks();
        expect(trails, hasLength(1));
        expect(distanceMeters(_at(0), trails.single.to), closeTo(720, 3));
      });
    });

    test('"minus 50 Meter", then "minus 100 Meter": 100 metres in all, not 150; the limit before fits', () {
      run((async, driveTo, say) {
        say('Tempo 60');
        driveTo(800);
        say('Tempo 80');
        for (final (meters, start) in [(50, 750.0), (100, 700.0), (30, 770.0), (100, 700.0)]) {
          driveTo(at + 40);
          now = now.add(const Duration(seconds: 10));
          say('minus $meters Meter');
          expect(startOf(80), closeTo(start, 3), reason: 'minus $meters');
          late final List<dynamic> trails;
          StorageService().ownTrails().then((t) => trails = t);
          async.flushMicrotasks();
          final sixty = trails.single;
          expect(distanceMeters(_at(0), sixty.to), closeTo(start, 3));
          expect(sixty.path.every((LatLng p) => distanceMeters(_at(0), p) <= start + 3), isTrue);
          expect(distanceMeters(sixty.path.last, sixty.to), lessThan(60), reason: 'no gap before the new limit');
        }
      });
    });

    for (final before in [70, 50]) {
      test('Tempo 70 over a remembered $before: one banner at most, and "zurück" brings all of it back', () {
        run((async, driveTo, say) {
          StorageService().addOwnTrail(
            OwnTrail(
              sign: before,
              kmh: before,
              roadClass: RoadClass.urban,
              from: _at(600),
              to: _at(2000),
              startedAt: DateTime(2026, 12, 20),
              endedAt: DateTime(2026, 12, 20),
              path: [for (var m = 600.0; m <= 2000; m += 20) _at(m)],
            ),
          );
          async.flushMicrotasks();
          c.limits.loadMarks();
          async.flushMicrotasks();
          driveTo(500);
          say('Tempo 70');
          final shown = <String>[];
          String? last = c.mic.banner;
          c.mic.addListener(() {
            if (c.mic.banner != null && c.mic.banner != last) shown.add(c.mic.banner!);
            last = c.mic.banner;
          });
          driveTo(1500);
          expect(shown, before == 70 ? isEmpty : ['Verstanden: 70, alte Werte hier entfernt']);
          say('zurück');
          async.elapse(const Duration(seconds: 2));
          late final List<OwnTrail> trails;
          StorageService().ownTrails().then((t) => trails = t);
          async.flushMicrotasks();
          expect(trails.single.kmh, before);
          expect(distanceMeters(_at(0), trails.single.from!), closeTo(600, 1));
          expect(distanceMeters(_at(0), trails.single.to!), closeTo(2000, 1));
        });
      });
    }

    test('the town border is put back too', () {
      run((async, driveTo, say) {
        say('Ortschaft minus 60 Meter');
        expect(c.limits.own.sign, 50);
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(340, 3));
        driveTo(500);
        expect(c.limits.own.sign, 50);
      });
    });

    test('"Ortschaft", a pause, "minus 100" without "Meter": one border, 100 m before the first word', () {
      run((async, driveTo, say) {
        speech.hearing(true); // at 400 m
        final c1 = SentenceCollector()..result('Ortschaft', isFinal: false);
        say(c1.settled()!);
        speech.hearing(false);
        driveTo(440);
        speech.hearing(true);
        c1.result('Ortschaft minus 100', isFinal: false);
        say(c1.settled()!);
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(300, 3));
      });
    });

    test('"Ortschaft", some seconds later "Ortschaft minus 100": the border moves, no second one', () {
      run((async, driveTo, say) {
        say('Ortschaft');
        speech.hearing(false);
        driveTo(800); // 20 seconds
        say('Ortschaft minus 100');
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(700, 3));
      });
    });

    test('two towns are two borders', () {
      run((async, driveTo, say) {
        say('Ortschaft');
        driveTo(3200);
        say('Ortschaft minus 100');
        expect(c.limits.townGates, hasLength(2));
      });
    });

    test('the border moves with "minus 100 Meter" also where 50 was in force already', () {
      run((async, driveTo, say) {
        say('Tempo 50');
        driveTo(3200);
        say('Ortschaft');
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(3200, 3));
        say('minus 100 Meter');
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(3100, 3));
        say('minus 40 Meter');
        expect(distanceMeters(_at(0), c.limits.townGates.single.at), closeTo(3160, 3), reason: 'the last number holds');
        expect(startOf(50), closeTo(400, 3), reason: 'the limit stays where it began');
      });
    });

    test('"minus 20 Meter" without a sign just set does nothing and says nothing', () {
      run((async, driveTo, say) {
        final before = voice.said.length;
        say('minus 20 Meter');
        expect(voice.said, hasLength(before));
        expect(c.limits.own.active, isFalse);
      });
    });
  });
}
