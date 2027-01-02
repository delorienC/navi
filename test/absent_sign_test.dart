import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/services/osm_points.dart';

import 'support/known_roads.dart';
import 'support/north_drive.dart';

/// The lights of the map, without the file.
class _Lights extends OsmPoints {
  final List<LatLng> at;
  _Lights(this.at);
  @override
  bool get ready => true;
  @override
  Future<void> load() async {}
  @override
  List<OsmPoint> around({required double south, required double west, required double north, required double east}) => [
    for (final p in at) (kind: OsmPointKind.light, at: p, bearing: null),
  ];
}

const _gone = RemoveSign(SignKind.trafficLightHere, absent: true);

void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => OsmPoints.instance = _Lights([NorthDrive.at(600), NorthDrive.at(900)]));
  tearDown(() => OsmPoints.instance = OsmPoints());

  test('the ways to say that a sign does not exist', () {
    for (final t in [
      'Ampel gibt es nicht',
      'Ampel gibt es hier nicht',
      'Ampel gibts nicht',
      "Ampel gibt's nicht",
      'Ampel gibt es nicht mehr',
      'Die Ampel gibt es nicht',
      'keine Ampel',
      'hier ist keine Ampel',
      'hier gibt es keine Ampel',
    ]) {
      expect(parseVoiceCommand(t), _gone, reason: t);
      expect(severalCommands(t), isNull, reason: t);
    }
    expect(parseVoiceCommand('Zebrastreifen gibt es nicht'), const RemoveSign(SignKind.zebra, absent: true));
    expect(parseVoiceCommand('Bahnübergang gibt es nicht'), const RemoveSign(SignKind.railCrossing, absent: true));
    for (final t in ['das gibt es nicht', 'keine Ahnung', 'gibt es nicht', 'da ist nicht viel los']) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
    expect(parseVoiceCommand('keine Baustelle mehr'), isA<RoadworksGone>());
  });

  test('said with a pause it is one sentence', () {
    final s = SentenceCollector()..result('Ampel', isFinal: false);
    expect(s.settled(), 'Ampel');
    s.result('Ampel gibt es nicht', isFinal: false);
    expect(s.settled(), 'Ampel gibt es nicht');
  });

  List<double> lights(NaviController c) => [
    for (final p in c.way.providedSigns(ownLimits: const [], ownSigns: const []))
      if (p.kind == SignKind.trafficLightHere) ((p.at.latitude - 50) * 111195).roundToDouble(),
  ];

  for (final game in [true, false]) {
    test('the light of the map goes for good, "zurück" brings it back (game ${game ? 'on' : 'off'})', () {
      northDrive((c, d, a) {
        c.game.setOn(game);
        c.mic.enable();
        a.flushMicrotasks();
        d.to(500);
        expect(lights(c), [600, 900]);
        final points = c.game.points;
        c.mic.handle('Ampel gibt es nicht');
        a.flushMicrotasks();
        expect(lights(c), [900]);
        expect(c.game.points, game ? points + 1 : points);
        c.mic.handle('zurück');
        a.flushMicrotasks();
        expect(lights(c), [600, 900]);
        expect(c.game.points, points);
        c.mic.handle('hier ist keine Ampel');
        a.flushMicrotasks();
        d.to(1200);
        d.restart(); // later, on the same road
        d.to(500);
        expect(lights(c), [900]);
      });
    });
  }

  test('"Ampel" heard first and then the whole sentence: no light of the driver is left', () {
    northDrive((c, d, a) {
      c.mic.enable();
      a.flushMicrotasks();
      d.to(560);
      c.mic.handle('Ampel');
      a.flushMicrotasks();
      expect(c.game.signs, hasLength(1));
      c.mic.handle('Ampel gibt es nicht');
      a.flushMicrotasks();
      expect(c.game.signs, isEmpty);
      expect(lights(c), [900]);
    });
  });
}
