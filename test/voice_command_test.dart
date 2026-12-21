import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/voice_command.dart';

void main() {
  group('limit', () {
    test('digits and words give the same command', () {
      for (final kmh in [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130]) {
        expect(parseVoiceCommand('Tempolimit $kmh'), SetLimit(kmh));
      }
      const words = {
        'zehn': 10, 'zwanzig': 20, 'dreißig': 30, 'vierzig': 40, 'fünfzig': 50,
        'sechzig': 60, 'siebzig': 70, 'achtzig': 80, 'neunzig': 90, 'hundert': 100,
        'hundert zehn': 110, 'hundertzwanzig': 120, 'einhundertdreißig': 130,
        'hundert dreißig': 130,
      };
      words.forEach((w, kmh) => expect(parseVoiceCommand('tempolimit $w'), SetLimit(kmh), reason: w));
    });

    test('misheard forms still work', () {
      expect(parseVoiceCommand('Tempo Limit 50'), const SetLimit(50));
      expect(parseVoiceCommand('Tempolimit fünfzig.'), const SetLimit(50));
      expect(parseVoiceCommand('tempo 30'), const SetLimit(30));
      expect(parseVoiceCommand('Tempolimit 50 km/h'), const SetLimit(50));
      expect(parseVoiceCommand('  TEMPOLIMIT   60 '), const SetLimit(60));
    });

    test('values that are no sign are ignored', () {
      for (final t in ['tempolimit 55', 'tempolimit 140', 'tempolimit 0', 'tempolimit', 'tempolimit fünf']) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });

    test('end', () {
      expect(parseVoiceCommand('Tempolimit Ende'), const LiftLimit());
      expect(parseVoiceCommand('Tempolimit aufgehoben'), const LiftLimit());
      expect(parseVoiceCommand('tempo limit ende'), const LiftLimit());
    });
  });

  group('roadworks', () {
    test('with and without limit', () {
      expect(parseVoiceCommand('Baustelle 70'), const StartRoadworks(70));
      expect(parseVoiceCommand('Baustelle siebzig'), const StartRoadworks(70));
      expect(parseVoiceCommand('Baustelle'), const StartRoadworks());
      expect(parseVoiceCommand('Baustelle 20'), const StartRoadworks(20));
    });

    test('end', () {
      expect(parseVoiceCommand('Baustelle Ende'), const EndRoadworks());
      expect(parseVoiceCommand('Baustelle beendet'), const EndRoadworks());
    });

    test('a wrong limit is ignored, not taken as roadworks without limit', () {
      expect(parseVoiceCommand('Baustelle 75'), isNull);
    });
  });

  group('other commands', () {
    test('closure, jam, back', () {
      expect(parseVoiceCommand('Sperre'), const ReportClosure());
      expect(parseVoiceCommand('Sperrung'), const ReportClosure());
      expect(parseVoiceCommand('Stau'), const ReportJam());
      expect(parseVoiceCommand('zurück'), const UndoLast());
    });
  });

  group('everything else is ignored', () {
    test('talk and sentences that do not begin with a keyword', () {
      for (final t in [
        '', '   ', 'hallo', 'wie geht es dir', 'ich glaube da vorne ist ein Stau',
        'das Tempolimit ist 50', 'der Stau ist weg', 'Stau auf der A5', 'Sperre hier lang',
        'Baustelle voraus', 'zurück zum Hotel bitte', 'fünfzig', 'Ende',
      ]) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });
  });
}
