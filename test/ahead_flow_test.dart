import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));

Map<String, dynamic> _way(int id, double a, double b, String maxspeed) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'primary', 'maxspeed': maxspeed},
  'geometry': [
    for (var i = 0; i <= 10; i++) {'lat': a + (b - a) * i / 10, 'lon': 10.0},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late StorageService storage;
  late FakeSpeech speech;
  late TestVoice voice;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = FakeSpeech();
    voice = TestVoice();
    now = DateTime(2026, 12, 22, 10);
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: storage = StorageService(),
      voice: voice,
      speech: speech,
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [_way(1, 50.0, 50.0045, '100'), _way(2, 50.0045, 50.018, '50')],
          }),
        ),
        wait: (_) async {},
      ),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
    c.ahead.caution.on = false; // the drop from 100 to 50 has its own test
  });

  tearDown(() => c.dispose());

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// 61 km/h: too fast for the 50 ahead.
  Future<void> driveTo(double lat, {double speed = 17}) async =>
      c.applyPosition(LatLng(lat, 10.0), speed: speed, accuracy: 5, heading: 0);

  Future<void> start() async {
    c.applyPosition(_start);
    await c.selectPlace(_goal);
    c.startNavigation();
    await settle();
    for (final lat in [50.0005, 50.001, 50.0015, 50.002]) {
      await driveTo(lat);
    }
  }

  test('a lower limit ahead is shown and said once, with the real distance', () async {
    await start();
    expect(c.limits.shownLimit, 100);
    expect(c.ahead.limitHint, isNull);
    await driveTo(50.0040); // about 100 m before the 50 sign
    final said = voice.said.where((t) => t.startsWith('Höchstens')).toList();
    expect(said, hasLength(1));
    expect(said.single, matches(RegExp(r'^Höchstens 50 in \d+0 Metern$')));
    expect(c.ahead.limitHint!.spot.kmh, 50);
    await driveTo(50.0042);
    await driveTo(50.0044);
    expect(voice.said.where((t) => t.startsWith('Höchstens')), hasLength(1));
    await driveTo(50.0060); // past the sign
    expect(c.ahead.limitHint, isNull);
  });

  test('slow enough for the lower limit ahead: shown, not said; speeding up says it', () async {
    await start();
    await driveTo(50.0039, speed: 13); // 47 km/h
    await driveTo(50.0040, speed: 13);
    expect(c.ahead.limitHint!.spot.kmh, 50);
    expect(voice.said.where((t) => t.startsWith('Höchstens')), isEmpty);
    await driveTo(50.0041);
    expect(voice.said.where((t) => t.startsWith('Höchstens')), hasLength(1));
  });

  test('the map says 50 inside a stretch the driver set to 100: no hint', () async {
    await storage.addOwnTrail(
      OwnTrail(
        sign: 100,
        kmh: 100,
        roadClass: RoadClass.rural,
        from: const LatLng(50.0030, 10.0),
        to: const LatLng(50.0070, 10.0),
        startedAt: DateTime(2026, 12, 20),
        endedAt: DateTime(2026, 12, 20),
      ),
    );
    await start();
    await driveTo(50.0030);
    await driveTo(50.0040);
    expect(c.limits.shownLimit, 100);
    expect(c.ahead.limitHint, isNull);
    expect(voice.said.where((t) => t.startsWith('Höchstens')), isEmpty);
  });

  Future<void> saveSixty(TimeWindow? window) => storage.addOwnTrail(
    OwnTrail(
      sign: 60,
      kmh: 60,
      roadClass: RoadClass.rural,
      from: const LatLng(50.0030, 10.0),
      to: const LatLng(50.0040, 10.0),
      startedAt: DateTime(2026, 12, 20),
      endedAt: DateTime(2026, 12, 20),
      window: window,
    ),
  );

  test('a saved limit of the evening is no hint at ten in the morning', () async {
    await saveSixty(const TimeWindow(22 * 60, 6 * 60));
    await start();
    await driveTo(50.0026);
    expect(c.ahead.limitHint?.spot.kmh, isNot(60), reason: 'it does not hold now');
    expect(voice.said.where((t) => t.contains('60')), isEmpty);
  });

  test('the same saved limit without hours is a hint', () async {
    await saveSixty(null);
    await start();
    await driveTo(50.0026);
    expect(c.ahead.limitHint?.spot.kmh, 60);
  });

  List<String> limitSaid() => voice.said.where((t) => t.startsWith('Höchstens')).toList();

  test('at only warnings the limit neither shown nor said', () async {
    await start();
    expect(c.toggleVoice(), VoiceLevel.warningsOnly);
    await driveTo(50.0040);
    expect(limitSaid(), isEmpty);
    expect(c.ahead.limitHint, isNull); // only at "on" or far too fast
  });

  test('at off nothing is said and the limit is not shown', () async {
    await start();
    c.toggleVoice();
    c.toggleVoice();
    expect(c.voiceLevel, VoiceLevel.off);
    await driveTo(50.0040);
    expect(voice.said.where((t) => !t.startsWith('Fahren')), isEmpty);
    expect(c.ahead.limitHint, isNull);
  });

  // Speed in m/s for km/h; the limit ahead is 50.
  Future<void> approach(double kmh) async {
    await start();
    c.toggleVoice(); // only warnings
    c.applyPosition(const LatLng(50.0034, 10.0), speed: kmh / 3.6, accuracy: 5, heading: 0);
    c.applyPosition(const LatLng(50.0040, 10.0), speed: kmh / 3.6, accuracy: 5, heading: 0);
  }

  test('only warnings: far too fast (21 over) says the limit', () async {
    await approach(71);
    expect(limitSaid(), hasLength(1));
    expect(c.ahead.limitHint, isNotNull);
  });

  test('only warnings: exactly 20 over does not', () async {
    await approach(70);
    expect(limitSaid(), isEmpty);
    expect(c.ahead.limitHint, isNull);
  });

  test('off: far too fast shows the limit, silent', () async {
    await start();
    c.toggleVoice();
    c.toggleVoice();
    c.applyPosition(const LatLng(50.0040, 10.0), speed: 80 / 3.6, accuracy: 5, heading: 0);
    expect(voice.said.where((t) => !t.startsWith('Fahren')), isEmpty);
    expect(c.ahead.limitHint, isNotNull);
  });

  test('own roadworks, closures and jams are shown at every level', () async {
    await start();
    c.toggleVoice();
    c.toggleVoice(); // off
    c.reports.add(ReportKind.closure, const LatLng(50.0050, 10.0));
    await driveTo(50.0042);
    expect(c.ahead.ownHints.map((h) => h.spot.kind), [AheadKind.closure]);
    expect(voice.said.where((t) => !t.startsWith('Fahren')), isEmpty);
  });

  test('a closure of the driver is said at on and at only warnings, not at off', () async {
    await start();
    c.reports.add(ReportKind.closure, const LatLng(50.0050, 10.0));
    await driveTo(50.0042);
    await driveTo(50.0043); // one hint is said per fix, the limit came first
    expect(voice.said.where((t) => t.startsWith('Sperre in')), hasLength(1));
    c.toggleVoice(); // only warnings: it was said, a second one is not made up
    c.reports.add(ReportKind.jam, const LatLng(50.0055, 10.0));
    await driveTo(50.0048);
    await driveTo(50.0049);
    expect(voice.said.where((t) => t.startsWith('Stau in')), hasLength(1));
    c.toggleVoice(); // off
    c.reports.add(ReportKind.roadworks, const LatLng(50.0075, 10.0));
    await driveTo(50.0068);
    await driveTo(50.0069);
    expect(voice.said.where((t) => t.startsWith('Baustelle voraus in')), isEmpty);
  });

  test('the microphone does not take the own announcement for a command', () async {
    await start();
    expect(await c.mic.enable(), isNotNull);
    c.reports.add(ReportKind.roadworks, const LatLng(50.0050, 10.0));
    await driveTo(50.0042);
    await driveTo(50.0043); // one hint per fix: the limit came first
    expect(voice.said.where((t) => t.startsWith('Baustelle voraus in')), hasLength(1));
    c.reports.remove(c.reports.all.single.id);
    // The recogniser may hear only a part of it: a lone command word.
    speech.say('Baustelle');
    await settle();
    expect(c.reports.has(ReportKind.roadworks), isFalse);
    // Later the same word is a command again.
    now = now.add(const Duration(seconds: 10));
    speech.say('Baustelle');
    await settle();
    expect(c.reports.has(ReportKind.roadworks), isTrue);
  });

  test('a warning of the detour (road reporter) follows the sound level and the microphone guard', () async {
    await start();
    expect(await c.mic.enable(), isNotNull);
    c.ahead.warn('Ich suche eine neue Route');
    expect(voice.said.where((t) => t.startsWith('Ich suche')), hasLength(1));
    c.toggleVoice();
    c.ahead.warn('Neue Route gefunden, sie umgeht die Unfallstelle');
    expect(voice.said.where((t) => t.startsWith('Neue Route')), hasLength(1)); // only warnings
    c.toggleVoice(); // off
    c.ahead.warn('Keine bessere Route, die alte Route bleibt');
    expect(voice.said.where((t) => t.startsWith('Keine bessere')), isEmpty);
  });
}
