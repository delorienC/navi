import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_game.dart';

void main() {
  test('a sign counts only with the word "Schild"', () {
    for (final t in ['hier ist rechts vor links', 'da ist eine Ampel', 'Stopp', 'Vorfahrtsstraße', 'Kinder', 'Kurve',
      'Vorfahrt gewähren', 'warum steht hier kein Stoppschild', 'das Schild ist blöd', 'Schild', 'Korrektur Vorfahrt',
      'Vorfahrt weg', 'blödes Schild', 'Stopp mit dem Schild Unsinn']) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
    expect(parseVoiceCommand('Vorfahrt löschen'), isNull);
    expect(parseVoiceCommand('Löschen'), const UndoLast());
  });

  test('every kind of sign is recognised, as compound and after "Schild"', () {
    for (final kind in SignKind.values) {
      if (kind == SignKind.trafficLightHere) continue; // "Ampel" with "Schild" is the warning, see lights_test
      for (final word in kind.words) {
        expect(parseVoiceCommand('$word Schild minus 40 Meter'), SetBack(ReportSigns([kind]), 40), reason: word);
        expect(parseVoiceCommand('Schild $word'), ReportSigns([kind]), reason: 'Schild $word');
        expect(parseVoiceCommand('$word Schild'), ReportSigns([kind]), reason: '$word Schild');
        expect(parseVoiceCommand(word), kind.bare ? ReportSigns([kind]) : isNull, reason: word);
      }
      expect(kind.said, isNot(contains('Schild')));
    }
  });

  test('the forms the recogniser writes', () {
    const forms = {
      'Vorfahrtsschild': SignKind.priority,
      'Vorfahrtsstraßenschild': SignKind.priorityRoad,
      'Stoppschild': SignKind.stop,
      'Stopp Schild': SignKind.stop,
      'Rechts-vor-links-Schild': SignKind.rightBeforeLeft,
      'da ist ein Ampelschild': SignKind.trafficLight,
      'Kurvenschild': SignKind.curve,
      'Kinderschild': SignKind.children,
      'Überholverbotsschild': SignKind.noOvertaking,
      'Bahnübergangsschild': SignKind.railCrossing,
      'Steigungsschild': SignKind.uphill,
      'Einbahnstraßenschild': SignKind.oneWay,
      'Spielstraßenschild': SignKind.calmZone,
      'Tempo-30-Zone Schild': SignKind.zone30,
      'Zone 30 Schild': SignKind.zone30,
      'Ende Zone 30 Schild': SignKind.zone30End,
      'Ende Vorfahrtsstraße Schild': SignKind.priorityRoadEnd,
      'Schild Vorfahrt gewähren': SignKind.giveWay,
      'Stopschild': SignKind.stop,
      'Stop Schild': SignKind.stop,
      'Stop-Schild': SignKind.stop,
      'Überholverbot LKW Schild': SignKind.noOvertakingTrucks,
      'Lkw-Überholverbotsschild': SignKind.noOvertakingTrucks,
      'Überholverbot für Lastwagen Schild': SignKind.noOvertakingTrucks,
      'Ende Lkw Überholverbot Schild': SignKind.noOvertakingTrucksEnd,
      'Schild Ende Überholverbot LKW': SignKind.noOvertakingTrucksEnd,
      'Digitale Anzeige': SignKind.digitalSign,
      'da ist eine digitale Anzeige': SignKind.digitalSign,
      'Digitale Anzeige Schild': SignKind.digitalSign,
    };
    forms.forEach((heard, kind) => expect(parseVoiceCommand(heard), ReportSigns([kind]), reason: heard));
  });

  test('every sign in the main form: "Schild" or "Verkehrsschild" first, then the name', () {
    for (final kind in SignKind.values) {
      if (kind == SignKind.trafficLightHere) continue;
      final name = kind.words.first;
      for (final mark in ['Schild', 'Verkehrsschild', 'Verkehrs Schild', 'Schild –', 'Verkehrsschild -']) {
        expect(parseVoiceCommand('$mark $name'), ReportSigns([kind]), reason: '$mark $name');
      }
      expect(parseVoiceCommand('Verkehrsschild $name minus 20 Meter'), SetBack(ReportSigns([kind]), 20), reason: name);
    }
    for (final t in ['Schild', 'Verkehrsschild', 'verkehrs schild', 'das Schild', 'Schild bitte']) {
      expect(isSignWordAlone(t), isTrue, reason: t);
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
    for (final t in ['Stoppschild', 'Schild Ampel', 'Verkehr', 'was für ein Schild']) {
      expect(isSignWordAlone(t), isFalse, reason: t);
    }
  });

  test('several signs in one sentence', () {
    const both = ReportSigns([SignKind.trafficLight, SignKind.priorityRoad]);
    expect(parseVoiceCommand('Schild Ampel, Vorfahrtsstraße'), both);
    expect(parseVoiceCommand('Ampelschild und Vorfahrtsstraßenschild'), both);
  });

  test('talk about a display is no sign', () {
    for (final t in ['die Anzeige ist kaputt', 'Anzeigetafel', 'Anzeigetafel gespeichert', 'das ist digital']) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
    expect(parseVoiceCommand('Digitale Anzeige weg'), const RemoveSign(SignKind.digitalSign));
    expect(parseVoiceCommand('Tempo 80 minus 900 Meter'), isNull);
    expect(parseVoiceCommand('Stoppschild minus 900 Meter'), isA<TooFarBack>());
  });

  test('the display keeps only its place, never a value or a limit', () {
    for (final t in ['Digitale Anzeige 80', 'Digitale Anzeige Tempo 80', 'Digitale Anzeige Tempolimit hundertzwanzig',
      'digitale Anzeige 100 km/h', 'Digitale Anzeige Stau', 'Digitale Anzeige Tempolimit Ende']) {
      expect(parseVoiceCommand(t), const ReportSigns([SignKind.digitalSign]), reason: t);
    }
    expect(parseVoiceCommand('Digitale Anzeige 80 minus 50 Meter'), const SetBack(ReportSigns([SignKind.digitalSign]), 50));
  });

  test('corrections', () {
    for (final t in ['Korrektur, Vorfahrt löschen', 'Korrektur Vorfahrtsschild löschen', 'Vorfahrtsschild weg',
      'Vorfahrtsschild entfernen bitte']) {
      expect(parseVoiceCommand(t), const RemoveSign(SignKind.priority), reason: t);
    }
    expect(const RemoveSign(SignKind.priority).matches, {SignKind.priority, SignKind.priorityRoad});
    expect(parseVoiceCommand('Stoppschild löschen'), const RemoveSign(SignKind.stop));
  });

  test('the game mode on and off', () {
    for (final t in ['Spielemodus', 'Spielmodus', 'Spiele Modus an', 'Spielen', 'Spielemodus bitte']) {
      expect(parseVoiceCommand(t), const SetGame(true), reason: t);
    }
    expect(parseVoiceCommand('Spielemodus aus'), const SetGame(false));
    expect(parseVoiceCommand('die Kinder spielen'), isNull);
  });

  test('"minus 20 Meter" goes with a sign, the limits stay what they were', () {
    expect(parseVoiceCommand('Vorfahrtsschild minus 20 Meter'), const SetBack(ReportSigns([SignKind.priority]), 20));
    expect(parseVoiceCommand('Tempo 30'), const SetLimit(30));
    expect(parseVoiceCommand('Baustelle 70'), const StartRoadworks(70));
    expect(hasCommandWord('Stoppschild'), isTrue);
  });

  test('nothing Navi says in the game is a command', () {
    final spoken = [
      for (final kind in SignKind.values) ...[
        kind.said,
        GameTexts.saved([kind.said]),
        GameTexts.removed(kind.said),
        GameTexts.moved([kind.said], 20),
      ],
      GameTexts.tooFarSpoken,
      GameTexts.nothingFound,
      GameTexts.saved(['Ampel', 'Vorfahrtsstraße']),
      GameTexts.already,
      GameTexts.noPosition,
      GameTexts.endSpoken(1),
      GameTexts.endSpoken(12),
    ];
    for (final text in spoken) {
      expect(parseVoiceCommand(text), isNull, reason: text);
      expect(text.toLowerCase(), isNot(anyOf(contains('schild'), contains('spielemodus'), contains('korrektur'))));
    }
  });

  group('a pause inside the sentence', () {
    String? after(String first, String then) {
      final c = SentenceCollector();
      c.result(first, isFinal: false);
      c.settled();
      c.result(then, isFinal: false);
      return c.settled();
    }

    test('does not cut signs off the word "Schild"', () {
      expect(after('Schild', 'Schild Ampel'), 'Schild Ampel');
      expect(after('Schild Ampel', 'Schild Ampel Vorfahrtsstraße'), 'Schild Ampel Vorfahrtsstraße');
      expect(after('Rechts vor links', 'Rechts vor links Schild'), 'Rechts vor links Schild');
      expect(after('Verkehrsschild', 'Verkehrsschild Stopp'), 'Verkehrsschild Stopp');
      expect(after('rechts vor links', 'rechts vor links Verkehrsschild'), 'rechts vor links Verkehrsschild');
      expect(after('Korrektur Vorfahrt', 'Korrektur Vorfahrt löschen'), 'Korrektur Vorfahrt löschen');
      expect(after('Digitale', 'Digitale Anzeige'), 'Digitale Anzeige');
    });

    test('what follows a finished command stays on its own', () {
      expect(after('Schild Ampel', 'Schild Ampel Zurück'), 'Zurück');
      expect(after('so ein Radio', 'so ein Radio Schild Ampel'), 'Schild Ampel');
      expect(after('Korrektur Vorfahrt löschen', 'Korrektur Vorfahrt löschen Stau'), 'Stau');
    });
  });
}
