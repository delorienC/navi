import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/ahead_scan.dart';
import 'package:navi/logic/ahead_watch.dart';
import 'package:navi/logic/echo_guard.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_accident.dart';
import 'package:navi/traffic_models.dart';

RouteTrafficEvent _ev(String id, TrafficKind kind, double from, double to, {bool accident = false}) =>
    RouteTrafficEvent(
      event: TrafficEvent(
        id: id,
        road: 'A8',
        kind: kind,
        title: 't',
        subtitle: 's',
        description: 'd',
        position: const LatLng(50, 10),
        geometry: const [LatLng(50, 10)],
        blocked: false,
        future: false,
        accident: accident,
      ),
      alongStart: from,
      alongEnd: to,
      offset: 0,
      blocksRoute: false,
    );

void main() {
  matrixTests();
  final scan = AheadScan();

  test('an accident with its jam is one spot: jam with accident', () {
    final spots = scan.traffic([
      _ev('a', TrafficKind.accident, 1000, 1100, accident: true),
      _ev('j', TrafficKind.jam, 800, 1000),
    ], 0);
    expect(spots, hasLength(1));
    expect(spots.single.kind, AheadKind.jamAccident);
    expect(spots.single.along, 800);
  });

  test('an accident alone is accident ahead; a plain jam stays a jam', () {
    final spots = scan.traffic([
      _ev('a', TrafficKind.accident, 1000, 1100, accident: true),
      _ev('j', TrafficKind.jam, 5000, 5500),
    ], 0);
    expect(spots.map((s) => s.kind), [AheadKind.accident, AheadKind.jam]);
  });

  test('the spoken accident warnings are never a command and do not end on a keyword', () {
    for (var m = 10; m <= 500; m += 10) {
      for (final t in [AccidentTexts.speakAccident(m), AccidentTexts.speakJamAccident(m)]) {
        expect(parseVoiceCommand(t), isNull, reason: t);
        expect(t.endsWith('Metern'), isTrue);
      }
    }
    for (final t in [
      AccidentTexts.speakSearching,
      AccidentTexts.speakFound,
      AccidentTexts.speakNone,
      AccidentTexts.speakOffline,
      AccidentTexts.speakUndone,
    ]) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
  });

  test('the hint says and shows the accident', () {
    const spot = AheadSpot('a', AheadKind.jamAccident, 300);
    final h = AheadHint(spot, 200);
    expect(h.spoken, 'Achtung, Unfall mit Stau in 200 Metern');
    expect(h.shown, 'Stau mit Unfall in 200 Meter');
  });
}

void matrixTests() {
  group('who may say what at which level', () {
    bool may(VoiceLevel level, AheadSpot spot, {double kmh = 50}) => AheadWatch(
          echo: EchoGuard(),
          say: (_) {},
          level: () => level,
          busy: () => false,
        ).mayDo(spot, kmh / 3.6);

    const accident = AheadSpot('a', AheadKind.accident, 300);
    const jamAccident = AheadSpot('b', AheadKind.jamAccident, 300);
    const works = AheadSpot('c', AheadKind.roadworks, 300);
    const limit50 = AheadSpot('d', AheadKind.limit, 300, kmh: 50);
    const ends = AheadSpot('e', AheadKind.limitEnds, 300);

    test('accident ahead and roadworks: at on and only warnings, not at off', () {
      for (final s in [accident, works]) {
        expect(may(VoiceLevel.on, s), isTrue);
        expect(may(VoiceLevel.warningsOnly, s), isTrue);
        expect(may(VoiceLevel.off, s), isFalse);
      }
    });

    test('a jam with accident is not said twice: the detour says it', () {
      for (final l in VoiceLevel.values) {
        expect(may(l, jamAccident), isFalse);
      }
    });

    test('a limit: at on when too fast for it, else only above 20 km/h over it, never at off', () {
      expect(may(VoiceLevel.on, limit50, kmh: 40), isFalse);
      expect(may(VoiceLevel.on, limit50, kmh: 50), isFalse);
      expect(may(VoiceLevel.on, limit50, kmh: 54), isTrue);
      expect(may(VoiceLevel.warningsOnly, limit50, kmh: 70), isFalse);
      expect(may(VoiceLevel.warningsOnly, limit50, kmh: 71), isTrue);
      expect(may(VoiceLevel.off, limit50, kmh: 120), isFalse);
      expect(may(VoiceLevel.on, ends), isTrue);
      expect(may(VoiceLevel.warningsOnly, ends), isFalse);
    });
  });
}
