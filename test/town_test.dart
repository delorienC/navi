import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/logic/voice_cue.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_town.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/town_sign.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);

RouteResult _routeWith(String type, [String? modifier, String? ref]) {
  final json = osrmNorth();
  final legs = ((json['routes'] as List).first as Map)['legs'] as List;
  (legs.first as Map)['steps'] = [
    {
      'distance': 1000.0,
      'duration': 70.0,
      'name': 'Hauptstraße',
      'maneuver': {
        'type': 'depart',
        'location': [10.0, 50.0],
      },
    },
    {
      'distance': 1000.0,
      'duration': 70.0,
      'name': 'Weg',
      'ref': ?ref,
      'maneuver': {
        'type': type,
        'modifier': ?modifier,
        'location': [10.0, _at(1000).latitude],
      },
    },
    {
      'distance': 0.0,
      'duration': 0.0,
      'name': '',
      'maneuver': {
        'type': 'arrive',
        'location': [10.0, 50.018],
      },
    },
  ];
  return RoutingService.parseOsrm(json, TravelMode.car).first;
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the words', () {
    test('Ortschaft starts the town, in every form', () {
      for (final s in [
        'Ortschaft',
        'Ortschaft Anfang',
        'Ort',
        'Ortseingang',
        'ortschaft bitte',
      ]) {
        expect(parseVoiceCommand(s), const StartTown(), reason: s);
      }
    });

    test('Ortschaft Ende ends it, in every form', () {
      for (final s in [
        'Ortschaft Ende',
        'Ortsende',
        'Ortsausgang',
        'Ortschaft zu Ende',
        'Ortschaft ist zu Ende',
      ]) {
        expect(parseVoiceCommand(s), const EndTown(), reason: s);
      }
    });

    test('ordinary talk is no command', () {
      for (final s in [
        'in der Ortschaft gestern',
        'wir fahren durch einen Ort',
        'das war ein schöner Ort',
        'Ortschaft 50',
        'Ort der Handlung',
        'Ortschaft liegt dahinter',
      ]) {
        expect(parseVoiceCommand(s), isNull, reason: s);
      }
    });

    test("Navi's own words are no command", () {
      expect(parseVoiceCommand(TownTexts.pillStart), isNull);
      expect(parseVoiceCommand(TownTexts.pillEnd), isNull);
    });
  });

  group('by voice', () {
    late NaviController c;
    late FakeSpeech speech;
    late TestVoice voice;
    var now = DateTime(2026, 12, 22, 10);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      speech = FakeSpeech();
      voice = TestVoice();
      c = NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(
          client: MockClient((_) async => jsonResponse({'features': []})),
        ),
        router: RoutingService(
          client: MockClient((_) async => jsonResponse(osrmNorth())),
        ),
        storage: StorageService(),
        voice: voice,
        speech: speech,
        keepAwake: TestKeepAwake(),
        now: () => now,
        overpass: OverpassService(
          client: MockClient((_) async => jsonResponse({'elements': []})),
          wait: (_) async {},
        ),
        traffic: TrafficService(
          client: MockClient((_) async => http.Response('[]', 200)),
        ),
      );
      c.applyPosition(const LatLng(50.0, 10.0));
      await c.selectPlace(
        const Place(
          name: 'Ziel',
          subtitle: 'Stadt',
          location: LatLng(50.018, 10.0),
        ),
      );
      c.startNavigation();
      c.applyPosition(
        const LatLng(50.001, 10.0),
        speed: 14,
        accuracy: 5,
        heading: 0,
      );
      expect(await c.mic.enable(), MicResult.on);
    });

    tearDown(() => c.dispose());

    Future<void> say(String s) async {
      speech.say(s);
      await Future<void>.delayed(Duration.zero);
    }

    test('"Ortschaft": 50 holds at once, with the cue, and the pill', () async {
      await say('Ortschaft');
      expect(c.limits.inTown, isTrue);
      expect(c.limits.own.sign, 50);
      expect(c.limits.shownLimit, 50);
      expect(c.mic.cue?.kind, CueKind.town);
      expect(c.mic.banner, TownTexts.pillStart);
    });

    test(
      '"Ortschaft Ende": no number, also when no Ortschaft was said before',
      () async {
        await say('Ortschaft Ende');
        expect(c.limits.inTown, isFalse);
        expect(c.limits.own.sign, liftSign);
        expect(c.limits.shownLimit, isNull);
        expect(c.mic.cue?.kind, CueKind.townEnd);
        expect(c.mic.banner, TownTexts.pillEnd);
      },
    );

    test(
      '"Ortschaft Ende" after "Ortschaft": the 50 is gone and shows no number',
      () async {
        await say('Ortschaft');
        await say('Ortschaft Ende');
        expect(c.limits.inTown, isFalse);
        expect(c.limits.shownLimit, isNull);
        expect(c.limits.over, isFalse);
      },
    );

    test('zurück takes back "Ortschaft", then "Ortschaft Ende"', () async {
      await say('Ortschaft');
      await say('Ortschaft Ende');
      await say('zurück');
      expect(c.limits.inTown, isTrue);
      expect(c.limits.own.sign, 50);
      now = now.add(const Duration(seconds: 10));
      await say('zurück');
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.active, isFalse);
    });

    test('a navigation that ends ends the town', () async {
      await say('Ortschaft');
      c.stopNavigation();
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.active, isFalse);
    });
  });

  group('turning inside the town', () {
    late StorageService storage;
    late SpeedWatch watch;

    SpeedWatch build() => SpeedWatch(
      OverpassService(
        client: MockClient(
          (_) async => jsonResponse({'remark': 'runtime error'}),
        ),
        wait: (_) async {},
      ),
      storage: storage,
    );

    void drive(double m) => watch.update(_at(m), 0, 20, along: m);

    Future<void> start(RouteResult route, {double at = 500}) async {
      watch.start(route);
      await _settle();
      drive(at);
    }

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storage = StorageService();
      watch = build();
    });
    tearDown(() => watch.dispose());

    test('a turn does not lift the 50 of the town', () async {
      await start(_routeWith('turn', 'right'));
      watch.startTown();
      drive(1100);
      expect(watch.inTown, isTrue);
      expect(watch.own.sign, 50);
      drive(1500);
      expect(watch.own.sign, 50);
    });

    test('a 30 inside the town ends at a turn, and the 50 is back', () async {
      await start(_routeWith('turn', 'right'));
      watch.startTown();
      watch.tapSign(30);
      expect(watch.shownLimit, 30);
      drive(1030);
      expect(watch.own.sign, 50);
      expect(watch.shownLimit, 50);
      expect(watch.inTown, isTrue);
    });

    test(
      '"Tempolimit Ende" inside the town ends the 30 and the 50 is back',
      () async {
        await start(_routeWith('depart'));
        watch.startTown();
        watch.tapSign(30);
        watch.tapSign(liftSign);
        expect(watch.own.sign, 50);
        expect(watch.shownLimit, 50);
        expect(watch.inTown, isTrue);
      },
    );

    test('tapping the 30 off inside the town brings the 50 back', () async {
      await start(_routeWith('depart'));
      watch.startTown();
      watch.tapSign(30);
      watch.tapSign(30);
      expect(watch.own.sign, 50);
    });

    test('"Tempolimit Ende" with only the 50 in force ends the town', () async {
      await start(_routeWith('depart'));
      watch.startTown();
      watch.tapSign(liftSign);
      expect(watch.inTown, isFalse);
      expect(watch.shownLimit, isNull);
    });

    test('leaving the route does not lift the 50 either', () async {
      await start(_routeWith('depart'));
      watch.startTown();
      watch.onRouteState(offRoute: true);
      expect(watch.own.sign, 50);
    });

    test('joining the motorway by the route ends the town and its 50', () async {
      await start(_routeWith('on ramp', 'slight right'));
      watch.startTown();
      expect(watch.inTown, isTrue);
      drive(1030);
      expect(watch.inTown, isFalse);
      expect(watch.own.active, isFalse);
    });

    test('the motorway ends the town and its 50, no ramp needed; a few metres do not', () async {
      await start(_routeWith('new name', null, 'A 5'));
      watch.startTown();
      drive(990);
      drive(1100);
      expect(watch.inTown, isTrue);
      expect(watch.own.sign, 50);
      drive(1200);
      expect(watch.inTown, isFalse);
      expect(watch.own.active, isFalse);
      expect(watch.townGates, hasLength(1), reason: 'only the one of "Ortschaft"');
    });

    test(
      'the town is no state without it being said: a plain 50 ends at a turn',
      () async {
        await start(_routeWith('turn', 'right'));
        watch.tapSign(50);
        drive(1030);
        expect(watch.own.active, isFalse);
        expect(watch.inTown, isFalse);
      },
    );

    test(
      'the 50 of the town is saved as a stretch with a start, like a set limit',
      () async {
        await start(_routeWith('depart'));
        watch.startTown();
        drive(900);
        watch.endTown();
        await _settle();
        final saved = (await storage.ownTrails()).map((t) => t.kmh);
        expect(saved, contains(50));
        // The town signs at the borders show them, not the limit marks.
        expect(watch.marks, isEmpty);
        expect(watch.townGates, hasLength(2));
      },
    );
  });

  group('on the screen', () {
    testWidgets('a small town sign sits on the big 50 while the town holds', (
      t,
    ) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Center(child: MapLimitSign(limit: 50, town: true)),
        ),
      );
      expect(find.byType(TownSign), findsOneWidget);
      await t.pumpWidget(
        const MaterialApp(home: Center(child: MapLimitSign(limit: 50))),
      );
      expect(find.byType(TownSign), findsNothing);
    });

    testWidgets('the badge is 30 wide and does not cover the number of the 50', (t) async {
      await t.pumpWidget(
        const MaterialApp(home: Center(child: MapLimitSign(limit: 50, town: true))),
      );
      final badge = t.getRect(find.byType(TownSign));
      expect(badge.width, 30);
      expect(badge.height, closeTo(22.5, 0.6));
      final number = t.getRect(find.text('50'));
      expect(badge.overlaps(number), isFalse);
    });

    testWidgets('the town sign is 4:3 and the ended one is crossed', (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Center(
            child: Column(
              children: [TownSign(width: 80), TownSign(width: 80, ended: true)],
            ),
          ),
        ),
      );
      expect(t.getSize(find.byType(TownSign).first), const Size(80, 60));
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
