import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/voice_command.dart';

void main() {
  group('limit', () {
    test('digits and words give the same command', () {
      for (final kmh in [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130]) {
        expect(parseVoiceCommand('Tempolimit $kmh'), SetLimit(kmh));
      }
      const words = {
        'zehn': 10,
        'zwanzig': 20,
        'dreißig': 30,
        'vierzig': 40,
        'fünfzig': 50,
        'sechzig': 60,
        'siebzig': 70,
        'achtzig': 80,
        'neunzig': 90,
        'hundert': 100,
        'hundert zehn': 110,
        'hundertzwanzig': 120,
        'einhundertdreißig': 130,
        'hundert dreißig': 130,
      };
      words.forEach((w, kmh) => expect(parseVoiceCommand('tempolimit $w'), SetLimit(kmh), reason: w));
    });

    test('talk heard before the keyword is skipped, the value must end the phrase', () {
      // seen in the emulator: the radio and the car come first
      expect(parseVoiceCommand('gehe so dadurch Sonnenbrille Tempolimit 40'), const SetLimit(40));
      expect(parseVoiceCommand('na dann Baustelle 70'), const StartRoadworks(70));
      expect(parseVoiceCommand('also Baustelle Ende'), const EndRoadworks());
      expect(parseVoiceCommand('ich fuhr Tempo 40 heute'), isNull);
    });

    test('misheard forms still work', () {
      expect(parseVoiceCommand('Tempo Limit 50'), const SetLimit(50));
      expect(parseVoiceCommand('Tempolimit fünfzig.'), const SetLimit(50));
      expect(parseVoiceCommand('tempo 30'), const SetLimit(30));
      expect(parseVoiceCommand('Tempolimit 50 km/h'), const SetLimit(50));
      expect(parseVoiceCommand('  TEMPOLIMIT   60 '), const SetLimit(60));
    });

    test('values that are no sign are ignored', () {
      for (final t in ['tempolimit', 'limit', 'tempo', 'tempolimit hallo']) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });

    test('a value that is no sign is rejected, not saved', () {
      for (final t in [
        'tempolimit 55',
        'tempolimit 140',
        'tempolimit 0',
        'tempolimit fünf',
        'tempolimit hundertvierzig',
      ]) {
        expect(parseVoiceCommand(t), const RejectedLimit(), reason: t);
      }
      expect(parseVoiceCommand('baustelle 75'), const RejectedLimit());
    });

    test('units, filler, umlauts and ss are tolerated', () {
      expect(parseVoiceCommand('Tempolimit fünfzig Kilometer'), const SetLimit(50));
      expect(parseVoiceCommand('tempolimit fuenfzig'), const SetLimit(50));
      expect(parseVoiceCommand('tempolimit dreissig'), const SetLimit(30));
      expect(parseVoiceCommand('Limit 80'), const SetLimit(80));
      expect(parseVoiceCommand('tempolimit ist zu ende'), const LiftLimit());
      expect(parseVoiceCommand('tempolimit kein limit'), const LiftLimit());
      expect(parseVoiceCommand('tempolimit frei'), const LiftLimit());
      expect(parseVoiceCommand('tempolimit Aufhebung'), const LiftLimit());
      expect(parseVoiceCommand('tempolimit vorbei'), const LiftLimit());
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

    test('more end words', () {
      expect(parseVoiceCommand('Baustelle ist zu Ende'), const EndRoadworks());
      expect(parseVoiceCommand('Baustelle fertig'), const EndRoadworks());
      expect(parseVoiceCommand('Baustellen 60'), const StartRoadworks(60));
    });
  });

  group('other commands', () {
    test('closure, jam, back', () {
      expect(parseVoiceCommand('Sperre'), const ReportClosure());
      expect(parseVoiceCommand('Sperrung'), const ReportClosure());
      expect(parseVoiceCommand('Stau'), const ReportJam());
      expect(parseVoiceCommand('zurück'), const UndoLast());
      for (final t in [
        'zurueck',
        'rückgängig',
        'rueckgaengig',
        'abbrechen',
        'löschen',
        'Straßensperre',
        'strassensperre',
      ]) {
        expect(parseVoiceCommand(t), isNotNull, reason: t);
      }
    });
  });

  group('everything else is ignored', () {
    test('talk and sentences that do not begin with a keyword', () {
      for (final t in [
        '',
        '   ',
        'hallo',
        'wie geht es dir',
        'ich glaube da vorne ist ein Stau',
        'der Stau ist weg',
        'ich fuhr Tempo 40 heute',
        '50',
        'fünfzig bitte',
        'Tempolimit bitte',
        'Geschwindigkeit',
        'Stau auf der A5',
        'Sperre hier lang',
        'zurück zum Hotel bitte',
        'fünfzig',
        'Ende',
      ]) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });
  });

  test('the short hint "Limit 50" on the landscape button is understood', () {
    expect(parseVoiceCommand('Limit 50'), const SetLimit(50));
    expect(parseVoiceCommand('Limit fünfzig'), const SetLimit(50));
    expect(parseVoiceCommand('Limit Ende'), const LiftLimit());
  });

  group('usual forms and mishearings (Teil E)', () {
    test('filler words around the value change nothing', () {
      for (final t in [
        'Tempolimit auf 50',
        'Tempolimit ist 50',
        'das Tempolimit ist 50',
        'Tempolimit 50 bitte',
        'Tempolimit auf fünfzig bitte',
        'Tempolimit jetzt 50',
        'bitte Tempolimit 50',
      ]) {
        expect(parseVoiceCommand(t), const SetLimit(50), reason: t);
      }
    });

    test('plural, glued, "er", "Geschwindigkeit" and "Tempo-Limit"', () {
      for (final t in [
        'Tempolimits 50',
        'Tempolimit50',
        'Limit 50',
        'Geschwindigkeit 50',
        'Tempolimit 50er',
        'Tempo-Limit 50',
        'Tempo Limit 50',
        'Limits 50',
      ]) {
        expect(parseVoiceCommand(t), const SetLimit(50), reason: t);
      }
    });

    test('the end in other words', () {
      for (final t in [
        'Tempolimit zu Ende',
        'Tempolimit Ende bitte',
        'Tempolimit ist zu Ende',
        'Limit aufgehoben bitte',
      ]) {
        expect(parseVoiceCommand(t), const LiftLimit(), reason: t);
      }
    });

    test('roadworks with a polite word', () {
      expect(parseVoiceCommand('Baustelle bitte'), const StartRoadworks());
      expect(parseVoiceCommand('Baustelle auf 70'), const StartRoadworks(70));
    });
  });
}
