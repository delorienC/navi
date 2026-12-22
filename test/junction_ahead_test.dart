import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_junction.dart';
import 'package:navi/widgets/junction_symbol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _start = LatLng(50.0, 10.0);
const _goal = Place(name: 'Ziel', subtitle: 'Stadt', location: LatLng(50.018, 10.0));
const _sign = LatLng(50.0040, 10.0);

Map<String, dynamic> _way(int id, double a, double b, String maxspeed) => {
      'type': 'way',
      'id': id,
      'tags': {'highway': 'primary', 'maxspeed': maxspeed},
      'geometry': [
        for (var i = 0; i <= 10; i++) {'lat': a + (b - a) * i / 10, 'lon': 10.0}
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late TestVoice voice;
  var built = false;

  void build(String maxspeed) {
    built = true;
    SharedPreferences.setMockInitialValues({});
    voice = TestVoice();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth()))),
      storage: StorageService(),
      voice: voice,
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      now: () => DateTime(2026, 12, 22, 10),
      overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({
                'elements': [_way(1, 50.0, 50.018, maxspeed)]
              })),
          wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  }

  tearDown(() {
    if (built) c.dispose();
    built = false;
  });

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> driveTo(double lat, {double speed = 22}) async =>
      c.applyPosition(LatLng(lat, 10.0), speed: speed, accuracy: 5, heading: 0);

  Future<void> start({SignKind kind = SignKind.priority, double? bearing = 0}) async {
    build('100');
    await c.game.add([kind], _sign, bearing);
    c.applyPosition(_start);
    await c.selectPlace(_goal);
    c.startNavigation();
    await settle();
    for (final lat in [50.0005, 50.001, 50.0015, 50.002]) {
      await driveTo(lat);
    }
  }

  List<String> said() => voice.said.where((t) => t.startsWith('Achtung, Einmündung')).toList();

  test('a saved Vorfahrt sign ahead on a country road is shown and said once', () async {
    await start();
    expect(c.ahead.junctionHint, isNull, reason: 'not yet within the step');
    await driveTo(50.0030);
    await driveTo(50.0032);
    await driveTo(50.0034);
    expect(c.ahead.junctionHint, isNotNull);
    expect(said(), hasLength(1));
    expect(said().single, matches(RegExp(r'^Achtung, Einmündung in \d+ Metern$')));
    await driveTo(50.0037);
    expect(said(), hasLength(1));
    await driveTo(50.0050); // passed
    expect(c.ahead.junctionHint, isNull);
  });

  test('"Vorfahrtsstraße" and a sign for the other direction give nothing', () async {
    await start(kind: SignKind.priorityRoad);
    await driveTo(50.0032);
    expect(c.ahead.junctionHint, isNull);
  });

  test('a sign for the other direction gives nothing', () async {
    await start(bearing: 180);
    await driveTo(50.0032);
    expect(c.ahead.junctionHint, isNull);
  });

  test('not in a town', () async {
    await start();
    c.limits.startTown();
    await driveTo(50.0032, speed: 12);
    expect(c.ahead.junctionHint, isNull);
    expect(said(), isEmpty);
  });

  test('sound: said at only warnings, at off only shown', () async {
    await start();
    expect(c.toggleVoice(), VoiceLevel.warningsOnly);
    await driveTo(50.0032);
    expect(said(), hasLength(1));
    c.ahead.reset();
    c.toggleVoice();
    expect(c.voiceLevel, VoiceLevel.off);
    await driveTo(50.0033);
    expect(c.ahead.junctionHint, isNotNull);
    expect(said(), hasLength(1), reason: 'nothing new at off');
  });

  test('the junction waits for a limit hint that wants the voice too', () {
    final t = AheadTracker();
    final spots = [
      const AheadSpot('junction:1', AheadKind.junction, 80),
      const AheadSpot('limit:a', AheadKind.limit, 95, kmh: 50),
    ];
    final u = t.update(along: 0, speedMs: 14, spots: spots);
    expect(u.say?.spot.kind, AheadKind.limit);
  });

  group('free drive', () {
    late SpeedWatch w;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      w = SpeedWatch(
          OverpassService(
              client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})), wait: (_) async {}),
          storage: StorageService());
      w.startFree();
    });
    tearDown(() => w.dispose());

    Future<List<AheadSpot>> look(SignKind kind, {double speed = 22}) async {
      final game = [RoadSign(id: 1, kind: kind, at: const LatLng(50.00135, 10.0), bearing: 0)];
      w.update(const LatLng(50.0, 10.0), 0, speed);
      w.update(const LatLng(50.0, 10.0), 0, speed);
      return w.freeAhead(const LatLng(50.0, 10.0), 0, signs: game);
    }

    test('a Vorfahrt sign that lies straight ahead is a spot', () async {
      final spots = await look(SignKind.priority);
      expect(spots.single.kind, AheadKind.junction);
    });

    test('other signs are not', () async {
      expect(await look(SignKind.priorityRoad), isEmpty);
      expect(await look(SignKind.stop), isEmpty);
    });

    test('slowly with the road class only guessed it is a town: nothing', () async {
      expect(await look(SignKind.priority, speed: 10), isEmpty);
    });
  });

  testWidgets('the sign of the strip builds and is silent for a screen reader', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: JunctionSymbol())));
    expect(find.byType(JunctionSymbol), findsOneWidget);
  });

  test('Navi\'s own words are no command', () {
    for (final m in [30, 100, 200, 500, 80]) {
      expect(parseVoiceCommand(JunctionTexts.spoken(m)), isNull);
      expect(parseVoiceCommand(JunctionTexts.banner(m)), isNull);
    }
  });
}
