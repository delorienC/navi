import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/texts_voice_ahead.dart';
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

  Future<void> say(String s) async {
    speech.say(s);
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> driveNorth(double meters) async {
    var lat = c.me!.latitude;
    final to = lat + meters / 111195;
    while (lat < to) {
      lat = (lat + 0.0002).clamp(0, to);
      now = now.add(const Duration(seconds: 1));
      c.applyPosition(LatLng(lat, 10.0), speed: 14, accuracy: 5, heading: 0, time: now);
    }
  }

  double ahead(LatLng p) => distanceMeters(c.me!, p);

  test('a limit in 300 m holds only from the sign, the old one stays before it', () async {
    await drive();
    await say('Tempo 50');
    await say('Tempo 70 in 300 Meter');
    expect(c.limits.own.sign, 50);
    expect(c.limits.plans.limits.single.left, closeTo(300, 5));
    expect(c.mic.banner, AheadVoiceTexts.banner('Tempo 70', '300\u00A0m'));
    await driveNorth(200);
    expect(c.limits.own.sign, 50);
    expect(c.limits.plans.limits.single.left, closeTo(100, 30));
    await driveNorth(140);
    expect(c.limits.own.sign, 70);
    expect(c.limits.plans.isEmpty, isTrue);
  });

  test('without metres the guess is 100 m and the banner says so', () async {
    await drive();
    await say('Tempo 30 voraus');
    expect(c.limits.plans.limits.single.left, closeTo(100, 5));
    expect(c.mic.banner, AheadVoiceTexts.bannerGuess('Tempo 30', '100\u00A0m'));
  });

  test('"zurück" takes an announced limit back', () async {
    await drive();
    await say('Tempo 70 in 300 Meter');
    await say('zurück');
    expect(c.limits.plans.isEmpty, isTrue);
  });

  test('a sign ahead on the route is set there, shown like other signs', () async {
    await drive();
    await c.game.setOn(true);
    await say('Ampel voraus');
    final sign = c.game.signs.single;
    expect(sign.kind, SignKind.trafficLightHere);
    expect(ahead(sign.at), closeTo(100, 5));
  });

  test('"Baustelle" then the whole sentence "in 1500 Meter": no mark here', () async {
    await drive();
    await say('Baustelle');
    expect(distanceMeters(c.reports.openRoadworks!.position, c.me!), lessThan(5));
    await say('Baustelle in 1500 Meter');
    expect(c.reports.openRoadworks, isNull);
    final works = c.reports.all.single;
    expect(works.ahead, isTrue);
    expect(ahead(works.position), closeTo(1500, 20));
  });

  test('"Baustelle minus 1500 Meter" means ahead', () async {
    await drive();
    await say('Baustelle minus 1500 Meter');
    expect(ahead(c.reports.all.single.position), closeTo(1500, 20));
  });

  test('"Ampel" then "Ampel voraus": the first is taken back', () async {
    await drive();
    await c.game.setOn(true);
    await say('Ampel');
    expect(c.game.signs, hasLength(1));
    await say('Ampel voraus');
    expect(c.game.signs, hasLength(1));
    expect(ahead(c.game.signs.single.at), closeTo(100, 5));
  });

  test('a sentence with a command word but no command shows what was heard, other talk is silent', () async {
    await drive();
    await say('Baustelle blubb');
    expect(c.mic.banner, AheadVoiceTexts.notUnderstoodBanner('Baustelle blubb'));
    await say('das war schön');
    await say('ich fuhr Tempo 40 heute');
    expect(c.mic.banner, AheadVoiceTexts.notUnderstoodBanner('Baustelle blubb'));
  });

  test('the unclear sentence goes with its place to the trip log', () async {
    await drive();
    final actions = DriveActions(c);
    String? heard;
    LatLng? at;
    actions.onUnclear = (h, p, b, w) {
      heard = h;
      at = p;
    };
    actions.unclear('Baustelle blubb', now);
    expect(heard, 'Baustelle blubb');
    expect(at, isNotNull);
  });
}
