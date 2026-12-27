import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/town_leave.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10);

/// A road straight north, from [a] to [b] metres.
Map<String, Object> _way(int id, double a, double b, String highway, String limit) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': highway, 'maxspeed': limit},
  'geometry': [
    for (final m in [a, b]) {'lat': _at(m).latitude, 'lon': 10.0},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NaviController c;
  late FakeSpeech speech;
  late DateTime now;
  var at = 0.0;

  void run(
    List<Map<String, Object>> ways,
    void Function(FakeAsync async, void Function(double, {double speed}) driveTo, void Function(String) say) body, {
    List<OwnTrail> saved = const [],
    List<TownGate> gates = const [],
  }) {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      for (final t in saved) {
        StorageService().addOwnTrail(t);
        async.flushMicrotasks();
      }
      StorageService().setTownGates(gates);
      async.flushMicrotasks();
      now = DateTime(2026, 12, 23, 8);
      at = 0;
      speech = FakeSpeech();
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
        storage: StorageService(),
        voice: TestVoice(),
        speech: speech,
        keepAwake: TestKeepAwake(),
        now: () => now,
        overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': ways})),
          wait: (_) async {},
        ),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );
      void driveTo(double m, {double speed = 15}) {
        while (at < m) {
          at += speed;
          now = now.add(const Duration(seconds: 1));
          c.applyPosition(_at(at), speed: speed, accuracy: 5, heading: 0, time: now);
          async.elapse(const Duration(seconds: 1));
        }
      }

      driveTo(300);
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

  OwnTrail own(int kmh, double a, double b) => OwnTrail(
    sign: kmh,
    kmh: kmh,
    roadClass: RoadClass.urban,
    from: _at(a),
    to: _at(b),
    startedAt: DateTime(2026, 12, 20),
    endedAt: DateTime(2026, 12, 20),
    path: [for (var m = a; m <= b; m += 20) _at(m)],
  );

  test('on the motorway the 50 of the town ends by itself, without a ramp and without a new border', () {
    run([_way(1, -500, 1000, 'secondary', '50'), _way(2, 1000, 9000, 'motorway', '120')], (async, driveTo, say) {
      say('Ortschaft');
      driveTo(950);
      expect(c.limits.shownLimit, 50);
      expect(c.limits.inTown, isTrue);
      driveTo(1400);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.active, isFalse);
      expect(c.limits.shownLimit, 120);
      expect(c.limits.townGates, hasLength(1));
    });
  });

  test('a limit set inside the town stays when the motorway ends the town', () {
    run([_way(1, -500, 1000, 'secondary', '50'), _way(2, 1000, 9000, 'motorway', '120')], (async, driveTo, say) {
      say('Ortschaft');
      driveTo(1050);
      say('Tempo 100');
      driveTo(1500);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.shownLimit, 100);
      driveTo(1700);
      expect(c.limits.shownLimit, 100);
    });
  });

  test('a border saved beside the motorway starts no town on it', () {
    run([_way(2, -500, 9000, 'motorway', '120')], gates: [TownGate(_at(800), 0)], (async, driveTo, say) {
      driveTo(1200);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.shownLimit, 120);
    });
  });

  test('a country road ends the town where the end sign is missing', () {
    run([_way(1, -500, 1000, 'secondary', '50'), _way(2, 1000, 9000, 'secondary', '100')], (async, driveTo, say) {
      say('Ortschaft');
      driveTo(1200);
      expect(c.limits.inTown, isTrue);
      driveTo(1500);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.shownLimit, 100);
    });
  });

  test('coming from the country road the town still begins, said early or at a saved border', () {
    final ways = [_way(1, -500, 1000, 'secondary', '100'), _way(2, 1000, 9000, 'secondary', '50')];
    run(ways, (async, driveTo, say) {
      driveTo(850, speed: 25);
      say('Ortschaft');
      driveTo(1500);
      expect(c.limits.inTown, isTrue);
      expect(c.limits.townGates, hasLength(1));
    });
    run(ways, gates: [TownGate(_at(1000), 0)], (async, driveTo, say) {
      driveTo(1500);
      expect(c.limits.inTown, isTrue);
      expect(c.limits.shownLimit, 50);
    });
  });

  test('without data of the map ten seconds at 80 end the town, a short burst does not', () {
    run(const [], (async, driveTo, say) {
      say('Ortschaft');
      driveTo(500, speed: 25);
      driveTo(700);
      expect(c.limits.inTown, isTrue);
      driveTo(1100, speed: 25);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.shownLimit, isNull);
    });
  });

  test('a 50 of the town once saved on the motorway does not come back, a real one does', () {
    OwnTrail fifty(double a, double b, int seconds) => OwnTrail(
      sign: 50,
      kmh: 50,
      roadClass: RoadClass.motorway,
      from: _at(a),
      to: _at(b),
      startedAt: DateTime(2026, 12, 23, 7),
      endedAt: DateTime(2026, 12, 23, 7, 0, seconds),
      path: [for (var m = a; m <= b; m += 20) _at(m)],
    );
    // Driven at 90 km/h, over at once, and at 48 km/h through road works.
    run(
      [_way(1, -500, 9000, 'motorway', '120')],
      saved: [fifty(600, 1600, 40), fifty(1800, 1800, 1), fifty(2400, 3000, 45)],
      (async, driveTo, say) {
        final seen = <int?>[];
        for (var m = 330.0; m < 3300; m += 15) {
          driveTo(m);
          if (seen.isEmpty || seen.last != c.limits.shownLimit) seen.add(c.limits.shownLimit);
        }
        expect(seen, [120, 50, 120]);
      },
    );
  });

  test('limits remembered inside the town hold there, are kept, and the 50 comes back after them', () {
    run(const [], saved: [own(70, 600, 1000), own(30, 1300, 1500)], (async, driveTo, say) {
      say('Ortschaft');
      final seen = <int?>[];
      for (var m = 330.0; m < 1800; m += 30) {
        driveTo(m);
        if (seen.isEmpty || seen.last != c.limits.shownLimit) seen.add(c.limits.shownLimit);
      }
      expect(seen, [50, 70, 50, 30, 50]);
      expect(c.limits.inTown, isTrue);
      late final List<OwnTrail> trails;
      StorageService().ownTrails().then((t) => trails = t);
      async.flushMicrotasks();
      expect(trails.map((t) => t.kmh), containsAll([70, 30]));
      final seventy = trails.firstWhere((t) => t.kmh == 70);
      expect(distanceMeters(_at(0), seventy.from!), closeTo(600, 1));
      expect(distanceMeters(_at(0), seventy.to!), closeTo(1000, 1));
    });
  });

  test('"Tempo 70, Schild Überholverbot": both are saved and shown in one banner', () {
    run(const [], (async, driveTo, say) {
      say('Spielemodus');
      say('Tempo 70, Schild Überholverbot');
      expect(c.limits.shownLimit, 70);
      expect(c.game.signs, hasLength(1));
      expect(c.mic.banner, 'Verstanden: Tempolimit 70, Überholverbot');
    });
  });

  test('"Schild Ampel" ... "Vorfahrtsstraße" farther on: one place, no second sign', () {
    run(const [], (async, driveTo, say) {
      say('Spielemodus');
      speech.hearing(true);
      say('Schild Ampel');
      speech.hearing(false);
      driveTo(at + 70, speed: 35);
      speech.hearing(true);
      say('Schild Ampel Vorfahrtsstraße');
      expect(c.game.signs, hasLength(2));
      expect(distanceMeters(c.game.signs.first.at, c.game.signs.last.at), lessThan(5));
    });
  });

  test('the counters start again at a new town', () {
    final leave = TownLeave();
    final t = DateTime(2026);
    bool fix(int s, {RoadClass? road, int? limit, double kmh = 60}) => leave.update(
      driven: 100,
      kmh: kmh,
      now: t.add(Duration(seconds: s)),
      road: road,
      limit: limit,
    );
    expect([fix(0, limit: 100), fix(1, limit: 100)], [false, false]);
    leave.restart();
    expect([fix(2, limit: 100), fix(3, limit: 100), fix(4, limit: 100)], [false, false, true]);
    expect(fix(5, limit: 70), isFalse);
    expect([fix(6, road: RoadClass.motorway), fix(7, road: RoadClass.motorway)], [false, true]);
  });
}
