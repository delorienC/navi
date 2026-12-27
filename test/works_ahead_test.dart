import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/road_reports.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/works_ahead.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts_voice_ahead.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m, {double east = 0}) => LatLng(50 + m * _metre, 10.0 + east * _metre / 0.6428);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NaviController c;
  late FakeSpeech speech;
  late TestVoice voice;
  late DateTime now;
  late StorageService storage;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 10);
    speech = FakeSpeech();
    voice = TestVoice();
    storage = StorageService();
    c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      router: RoutingService(client: MockClient((_) async => jsonResponse(osrmNorth(end: 50.045)))),
      storage: storage,
      voice: voice,
      speech: speech,
      keepAwake: TestKeepAwake(),
      now: () => now,
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
  });
  tearDown(() => c.dispose());

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 30));

  /// One fix per second at 50 km/h going north from [m], [east] metres to the east.
  Future<double> drive(double m, double metres, {double east = 0, double heading = 0}) async {
    var at = m;
    for (var i = 0; i < metres / 14; i++) {
      now = now.add(const Duration(seconds: 1));
      at += 14;
      c.applyPosition(
        _at(at, east: east),
        speed: 14,
        accuracy: 5,
        heading: heading,
        time: now,
      );
    }
    await idle();
    return at;
  }

  Future<void> navigate() async {
    c.applyPosition(_at(0), speed: 14, accuracy: 5, heading: 0, time: now);
    await c.selectPlace(Place(name: 'Ziel', subtitle: '', location: _at(5000)));
    c.startNavigation();
    await idle();
  }

  Future<void> say(String text) async {
    speech.say(text);
    await idle();
  }

  RoadReport? works() => c.reports.ofKind(ReportKind.roadworks);

  test('on the Autobahn a sign said again 100 m later is the same one, in town it is another', () async {
    for (final (speed, start, count) in [(33.0, 0.0, 1), (12.0, 2000.0, 3)]) {
      c.applyPosition(_at(start), speed: speed, accuracy: 5, heading: 0, time: now);
      await c.game.add([SignKind.stop], _at(start), 0);
      await c.game.add([SignKind.stop], _at(start + 100), 0);
      expect(c.game.signs, hasLength(count), reason: '$speed m/s');
    }
  });

  group('on a route', () {
    setUp(() async {
      await navigate();
      await c.mic.enable();
    });

    test('"Baustelle 2 Kilometer voraus" is marked 2 km ahead of the car, not at the car', () async {
      final at = await drive(0, 300);
      await say('Baustelle 2 Kilometer voraus');
      final r = works()!;
      expect(r.ahead, isTrue);
      expect(r.open, isFalse, reason: 'not the roadworks the car is in');
      expect(r.kmh, isNull);
      expect(distanceMeters(r.position, _at(at + 2000)), lessThan(60));
      expect(c.mic.banner, AheadVoiceTexts.roadworksAheadBanner(2000));
      expect(c.limits.own.active, isFalse, reason: 'no limit at the car');
    });

    test('it counts from the place where the driver spoke, not from where the car is now', () async {
      await drive(0, 300);
      speech.hearing(true); // the driver begins to speak here
      await drive(300, 56); // 4 s later the sentence is finished
      await say('Baustelle in 800 Metern');
      expect(distanceMeters(works()!.position, _at(300 + 800)), lessThan(60));
    });

    test('the mark is announced as a hint ahead', () async {
      final at = await drive(0, 300);
      await say('Baustelle 1 Kilometer voraus');
      await drive(at, 940);
      expect(c.ahead.ownHints.map((h) => h.spot.kind.name), contains('roadworks'));
    });

    test('said again on the way, or announced again: the same roadworks, one mark', () async {
      final at = await drive(0, 300);
      await say('Baustelle 70');
      final first = works()!;
      await say('Baustelle Ende');
      await drive(at, 28);
      await say('Baustelle 70');
      expect(c.reports.all, hasLength(1));
      expect(works()!.id, first.id);
      expect(works()!.position, first.position);
    });

    test('announced where roadworks are known: a confirmation, "zurück" keeps the old mark', () async {
      final known = c.reports.add(ReportKind.roadworks, _at(1500), bearing: 0);
      c.reports.endRoadworks(_at(1600));
      final other = c.reports.add(ReportKind.roadworks, _at(1500, east: -10), bearing: 180);
      c.reports.endRoadworks(_at(1400, east: -10));
      await drive(0, 300);
      await say('Baustelle in 1100 Metern');
      expect({for (final r in c.reports.all) r.id}, {known.id, other.id});
      expect(c.reports.all.firstWhere((r) => r.id == known.id).ahead, isTrue);
      await say('zurück');
      expect(c.reports.all.firstWhere((r) => r.id == known.id).end, isNotNull);
      expect(c.reports.all, hasLength(2));
    });

    for (final (bearing, told) in [(0.0, true), (180.0, false)]) {
      test(
        'roadworks seen when driving $bearing degrees: ${told ? 'a hint' : 'no hint, the other side of the road'}',
        () async {
          c.reports.add(ReportKind.roadworks, _at(1300, east: -10), bearing: bearing);
          c.reports.endRoadworks(_at(1290, east: -10));
          final at = await drive(0, 300);
          await drive(at, 940);
          expect(c.ahead.ownHints.any((h) => h.spot.kind.name == 'roadworks'), told);
        },
      );
    }

    test('"zurück" takes it away again', () async {
      await drive(0, 300);
      await say('Baustelle 2 Kilometer voraus');
      expect(works(), isNotNull);
      await say('zurück');
      expect(works(), isNull);
    });

    test('when the car reaches it, it is the roadworks the car is in', () async {
      final at = await drive(0, 300);
      await say('Baustelle 400 Meter voraus');
      await drive(at, 200);
      expect(works()!.ahead, isTrue);
      await drive(at + 200, 300);
      expect(works()!.ahead, isFalse);
      expect(works()!.open, isTrue);
    });

    test('it stays when the driver leaves the route before it', () async {
      final at = await drive(0, 300);
      await say('Baustelle 1 Kilometer voraus');
      await drive(at, 200, east: 300, heading: 90);
      expect(works()!.ahead, isTrue);
    });

    test('more than 10 km is told, nothing is entered', () async {
      await drive(0, 300);
      await say('Baustelle in 20 Kilometern');
      expect(works(), isNull);
      expect(c.mic.banner, AheadVoiceTexts.roadworksAheadTooFar);
    });

    test('"Baustelle 70" stays roadworks with a limit at the car', () async {
      await drive(0, 300);
      await say('Baustelle 70');
      final r = works()!;
      expect(r.ahead, isFalse);
      expect(r.kmh, 70);
    });

    test('the mark is saved with its flag', () async {
      await drive(0, 300);
      await say('Baustelle 2 Kilometer voraus');
      final saved = RoadReport.decode(works()!.encode())!;
      expect(saved.ahead, isTrue);
      expect(saved.open, isFalse);
    });
  });

  group('without a route nothing is guessed', () {
    setUp(() async {
      await c.mic.enable();
      await drive(0, 400); // free drive begins
    });

    test('the roadworks are noted, not marked', () async {
      await say('Baustelle 2 Kilometer voraus');
      expect(works(), isNull);
      expect(c.reporter.works.noted, isNotNull);
      expect(c.mic.banner, AheadVoiceTexts.roadworksAheadNoRouteBanner(2000));
    });

    test('they are entered where the car has driven that far', () async {
      var at = await drive(400, 0);
      await say('Baustelle 600 Meter voraus');
      final from = at;
      at = await drive(at, 420);
      expect(works(), isNull, reason: 'not yet driven');
      at = await drive(at, 280);
      final r = works()!;
      expect(r.open, isTrue);
      expect(r.announced, isTrue, reason: 'given from afar, never sent to OpenStreetMap');
      expect(distanceMeters(r.position, _at(from + 600)), lessThan(40));
      expect(c.reporter.works.noted, isNull);
    });

    test('a turn before that drops the note', () async {
      final at = await drive(400, 0);
      await say('Baustelle 2 Kilometer voraus');
      final up = await drive(at, 200);
      // a tight turn to the east and on
      for (var i = 1; i <= 40; i++) {
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(_at(up, east: i * 8.0), speed: 8, accuracy: 5, heading: 90, time: now);
      }
      await idle();
      expect(c.reporter.works.noted, isNull);
      await drive(up, 2500, east: 320, heading: 90);
      expect(works(), isNull);
    });

    test('"zurück" drops the note', () async {
      await say('Baustelle 2 Kilometer voraus');
      await say('zurück');
      expect(c.reporter.works.noted, isNull);
    });
  });

  group('WorksAhead', () {
    test('a mark nearer than 30 m is put 30 m ahead of the car', () {
      final reports = RoadReports(storage: storage);
      final works = WorksAhead(reports, () {});
      final route = RoutingService.parseOsrm(osrmNorth(end: 50.045), TravelMode.car).first;
      final r = works.announce(60, 200, route: route, along: 500)!;
      expect(projectOnLine(r.position, route.points, route.cumulative).along, closeTo(530, 3));
    });
  });

  group('Baustelle weg', () {
    setUp(() async {
      await navigate();
      await c.mic.enable();
    });

    test('the roadworks at the car and the limit saved with them go', () async {
      await drive(0, 300);
      await say('Baustelle 70');
      final at = await drive(300, 280);
      expect(c.limits.marks.map((m) => m.kmh), contains(70));
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle weg');
      expect(works(), isNull);
      expect(c.limits.own.active, isFalse);
      expect(c.mic.banner, AheadVoiceTexts.roadworksGoneBanner);
      now = now.add(const Duration(seconds: 5));
      await say('Baustelle weg'); // nothing left now
      expect(c.mic.banner, AheadVoiceTexts.roadworksNoneBanner);
      expect(at, greaterThan(0));
    });

    test('roadworks far away are not touched', () async {
      await drive(0, 300);
      await say('Baustelle 3 Kilometer voraus');
      await say('Baustelle weg');
      expect(works(), isNotNull);
      expect(c.mic.banner, AheadVoiceTexts.roadworksNoneBanner);
    });

    test('a mark just ahead goes, one behind within 150 m too', () async {
      final at = await drive(0, 300);
      await say('Baustelle 300 Meter voraus');
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle ist nicht mehr da');
      expect(works(), isNull);
      expect(at, greaterThan(0));
    });

    test('"zurück" brings the roadworks and their limit back', () async {
      await drive(0, 300);
      await say('Baustelle 70');
      await drive(300, 280);
      now = now.add(const Duration(minutes: 4)); // no longer fresh
      await say('Baustelle weg');
      await say('zurück');
      expect(works()!.kmh, 70);
    });
  });

  test('what Navi says never reads as a command', () {
    final said = <String>[
      for (final m in [100, 500, 800, 1000, 1500, 2000, 10000]) ...[AheadVoiceTexts.roadworksAheadSemantics(m)],
      AheadVoiceTexts.roadworksAheadNoRouteBanner(2000),
      AheadVoiceTexts.roadworksAheadTooFar,
      AheadVoiceTexts.roadworksNoneBanner,
      for (final k in [30, 50, 70]) AheadVoiceTexts.limitChangedBanner(k),
    ];
    for (final t in said) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
  });
}
