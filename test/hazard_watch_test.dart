import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/texts_hazard.dart';

import 'support/known_roads.dart';
import 'support/north_drive.dart';

/// Remembered danger signs are said ahead.
void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  TestWidgetsFlutterBinding.ensureInitialized();

  /// Puts signs at 1500 m on an earlier drive; [body] drives there again.
  void again(
    List<SignKind> kinds,
    void Function(NaviController c, NorthDrive d, List<String> Function() said) body, {
    double bearing = 0,
  }) {
    northDrive((c, d, a) {
      c.game.add(kinds, NorthDrive.at(1500), bearing);
      a.flushMicrotasks();
      d.to(1600);
      d.park();
      d.restart();
      List<String> said() => [
        for (final s in d.voice.said)
          if (HazardTexts.said.values.any(s.contains)) s,
      ];
      expect(said(), isEmpty, reason: 'not on the trip it was put in');
      body(c, d, said);
    });
  }

  test('once, about ten seconds before the sign, and again on the next drive', () {
    again([SignKind.rockfall], (c, d, said) {
      d.to(1260);
      expect(said(), isEmpty);
      d.to(1340);
      expect(said(), ['In 200 Metern droht Steinschlag']);
      d.to(1700);
      expect(said(), hasLength(1));
      d.park();
      d.restart();
      d.to(1700);
      expect(said(), hasLength(2));
    });
  });

  test('two signs at one place are one announcement', () {
    again([SignKind.rockfall, SignKind.oncoming], (c, d, said) {
      d.to(1700);
      expect(said(), ['In 200 Metern droht Steinschlag. Danach kommt dir Verkehr entgegen.']);
    });
  });

  test('not in the other direction, not for signs that are no danger', () {
    again([SignKind.rockfall], (c, d, said) {
      d.to(1700);
      expect(said(), isEmpty);
    }, bearing: 180);
    again([SignKind.parkingDisc, SignKind.pedestrians, SignKind.greenArrow], (c, d, said) {
      d.to(1700);
      expect(said(), isEmpty);
    });
  });

  test('a bend only when the car is fast', () {
    for (final (speed, times) in const [(15.0, 0), (20.0, 1)]) {
      again([SignKind.curveRight], (c, d, said) {
        d.speed = speed;
        d.to(1700);
        expect(said(), hasLength(times), reason: '$speed m/s');
      });
    }
  });

  test('silent with the sound off, and with the game mode off', () {
    again([SignKind.rockfall], (c, d, said) {
      c.prefs.voiceLevel = VoiceLevel.off;
      d.to(1700);
      expect(said(), isEmpty);
    });
    again([SignKind.rockfall], (c, d, said) {
      c.game.setOn(false);
      d.to(1700);
      expect(said(), isEmpty);
    });
  });

  test('no announcement is a command for the microphone', () {
    for (final kind in HazardTexts.said.keys) {
      for (final s in [
        HazardTexts.spoken([kind], 200),
        HazardTexts.spoken([SignKind.danger, kind], 200),
      ]) {
        expect(parseVoiceCommand(s), isNull, reason: s);
        expect(severalCommands(s), anyOf(isNull, isEmpty), reason: s);
      }
    }
  });
}
