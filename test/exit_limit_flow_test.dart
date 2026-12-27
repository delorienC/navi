import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_signs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _m = 1 / 111195.0;
LatLng _at(double north, [double east = 0]) => LatLng(50 + north * _m, 10 + east * _m * 1.556);

Map<String, dynamic> _way(int id, String highway, String limit, List<LatLng> line) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': highway, 'maxspeed': limit, 'oneway': 'yes'},
  'geometry': [
    for (final p in line) {'lat': p.latitude, 'lon': p.longitude},
  ],
};

/// "Tempo 60 rechts" on a motorway without a destination, with an exit at
/// 1500 m.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ramp = [_at(1500), _at(1600, 14), _at(1700, 40), _at(1900, 130), _at(2100, 260), _at(2300, 390)];
  late NaviController c;
  late FakeSpeech speech;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 23, 10);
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
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [
              _way(1, 'motorway', '120', [_at(0), _at(1500)]),
              _way(2, 'motorway', '120', [_at(1500), _at(6000)]),
              _way(3, 'motorway_link', '80', ramp),
            ],
          }),
        ),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });

  tearDown(() => c.dispose());

  Future<void> along(List<LatLng> line) async {
    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1], b = line[i], n = (distanceMeters(a, b) / 20).ceil();
      for (var k = 1; k <= n; k++) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(
          LatLng(a.latitude + (b.latitude - a.latitude) * k / n, a.longitude + (b.longitude - a.longitude) * k / n),
          speed: 20,
          accuracy: 5,
          heading: bearingDegrees(a, b),
          time: now,
        );
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }

  Future<void> say(String s) async {
    speech.say(s);
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  /// Stands long enough for the free drive to end.
  Future<void> park() async {
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(minutes: 1));
      c.applyPosition(ramp.last, speed: 0, accuracy: 5, heading: 0, time: now);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.free.active, isFalse);
  }

  Future<void> toTheSign() async {
    await along([_at(0), _at(1100)]);
    expect(await c.mic.enable(), MicResult.on);
    expect(c.limits.shownLimit, 120);
    await say('Tempo 60 rechts');
  }

  test('on the motorway nothing changes; on the exit the 60 holds', () async {
    await toTheSign();
    expect(c.mic.banner, SignNames.exitBanner(60));
    expect(c.limits.shownLimit, 120);
    await along([_at(1100), _at(1500)]);
    expect(c.limits.shownLimit, 120);
    await along(ramp);
    expect(c.limits.own.sign, 60);
    expect(c.limits.shownLimit, 60);
  });

  test('driving past the exit: nothing happens', () async {
    await toTheSign();
    await along([_at(1100), _at(3500)]);
    expect(c.limits.own.active, isFalse);
    expect(c.limits.shownLimit, 120);
    expect(c.limits.exitPlan.waiting, isFalse);
  });

  test('"zurück" before the exit takes it back', () async {
    await toTheSign();
    await say('zurück');
    await along([_at(1100), _at(1500)]);
    await along(ramp);
    expect(c.limits.own.active, isFalse);
  });

  test('the next time, the motorway beside the exit does not get the 60', () async {
    await toTheSign();
    await along([_at(1100), _at(1500)]);
    await along(ramp);
    c.limits.release();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect((await StorageService().ownTrails()).single.exit, isTrue);
    await park();
    await along([_at(0), _at(1400)]);
    for (var m = 1400.0; m < 2400; m += 100) {
      await along([_at(m), _at(m + 100)]);
      expect(c.limits.shownLimit, 120, reason: '$m');
    }
  });

  test('the next time, the exit gets it again', () async {
    await toTheSign();
    await along([_at(1100), _at(1500)]);
    await along(ramp);
    c.limits.release();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await park();
    await along([_at(0), _at(1500)]);
    await along(ramp.sublist(0, 5));
    expect(c.limits.shownLimit, 60);
  });
}
