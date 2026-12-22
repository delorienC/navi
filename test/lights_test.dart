import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_game.dart';
import 'package:navi/texts_length.dart';
import 'package:navi/texts_mic.dart';

const _here = SignKind.trafficLightHere;
const _warn = SignKind.trafficLight;

void main() {
  void reads(String heard, List<SignKind> kinds) =>
      expect(parseVoiceCommand(heard), ReportSigns(kinds), reason: heard);

  test('"Ampel" is the lights, "Schild Ampel" the warning sign', () {
    reads('Ampel', [_here]);
    reads('Ampel hier', [_here]);
    reads('Schild Ampel', [_warn]);
    reads('Schild: eine Ampel', [_warn]);
    reads('Ampelschild', [_warn]);
    reads('Ampel Schild', [_warn]);
    reads('Verkehrsschild Ampel', [_warn]);
    reads('Schild Ampel, Vorfahrtsstraße', [_warn, SignKind.priorityRoad]);
    reads('Ampelschild Vorfahrtsstraße', [_warn, SignKind.priorityRoad]);
  });

  test('both kinds of entry in one sentence', () {
    reads('Ampel, Schild Vorfahrt achten', [_here, SignKind.giveWay]);
    reads('Ampel, Stoppschild', [_here, SignKind.stop]);
    reads('Stoppschild Ampel', [SignKind.stop, _here]);
    reads('Schild Vorfahrt Ampel', [SignKind.priority, _here]);
  });

  test('"Ampel" leads the signs that stand at the lights, without "Schild"', () {
    reads('Ampel, Vorfahrtsstraße', [_here, SignKind.priorityRoad]);
    reads('Ampel Vorfahrt Straße', [_here, SignKind.priorityRoad]);
    reads('Ampel und Vorfahrt achten', [_here, SignKind.giveWay]);
    expect(parseVoiceCommand('Ampel Vorfahrtsstraße minus 50m'),
        const SetBack(ReportSigns([_here, SignKind.priorityRoad]), 50));
    for (final heard in ['Vorfahrtsstraße', 'Vorfahrtsstraße Ampel', 'da ist eine Ampel Vorfahrtsstraße', 'Ampel vor der Kurve']) {
      expect(parseVoiceCommand(heard), isNull, reason: heard);
    }
    final c = SentenceCollector();
    c.result('Ampel', isFinal: false);
    expect(c.settled(), 'Ampel');
    c.result('Ampel Vorfahrtsstraße', isFinal: false);
    expect(c.settled(), 'Ampel Vorfahrtsstraße');
  });

  test('talk with "Ampel" in it does nothing', () {
    for (final heard in const [
      'da ist eine Ampel',
      'noch eine Ampel',
      'die Ampel',
      'rote Ampel',
      'an der Ampel links',
      'Ampel ist grün',
    ]) {
      expect(parseVoiceCommand(heard), isNull, reason: heard);
    }
  });

  test('"minus" and removing', () {
    expect(parseVoiceCommand('Ampel minus 50 Meter'), const SetBack(ReportSigns([_here]), 50));
    expect(parseVoiceCommand('Ampel weg'), const RemoveSign(_here));
    expect(parseVoiceCommand('Korrektur Ampel löschen'), const RemoveSign(_here));
    expect(parseVoiceCommand('Korrektur Schild Ampel löschen'), const RemoveSign(_warn));
    expect(parseVoiceCommand('Ampelschild weg'), const RemoveSign(_warn));
    expect(const RemoveSign(_here).otherwise, {_warn});
    expect(const RemoveSign(_warn).otherwise, isEmpty);
  });

  test('a "Schild" after a pause never turns "Ampel" into the warning sign', () {
    final c = SentenceCollector();
    c.result('Ampel', isFinal: false);
    expect(c.settled(), 'Ampel');
    c.result('Ampel Schild', isFinal: false);
    expect(c.settled(), 'Schild');
  });

  test('what Navi says about the lights is no command', () {
    for (final kind in const [_here, _warn]) {
      for (final said in [
        GameTexts.saved([kind.said]),
        GameTexts.saved([kind.said, SignKind.giveWay.said]),
        GameTexts.saved([SignKind.giveWay.said, kind.said]),
        GameTexts.moved([kind.said], 50),
        LengthTexts.said(kind.said, 500),
        MicTexts.savedBack(kind.said, 50),
        GameTexts.lightRemovedSpoken,
        GameTexts.already,
      ]) {
        expect(parseVoiceCommand(said), isNull, reason: said);
      }
    }
    expect(GameTexts.saved([_here.said]), 'Ampel eingetragen');
    expect(GameTexts.saved([_warn.said]), 'Ampelwarnung gespeichert');
  });
}
