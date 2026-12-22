import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_length.dart';

void main() {
  const wild = ReportSigns([SignKind.wildlife]);

  test('a sign with a length', () {
    for (final (heard, meters) in const [
      ('Schild Wildwechsel 1,2 Kilometer', 1200),
      ('Schild – Wild – 800 Meter', 800),
      ('Schild Wild 1,2 km', 1200),
      ('Schild Wild eins Komma zwei Kilometer', 1200),
      ('Schild Wild anderthalb Kilometer', 1500),
      ('Schild Wild für 2 Kilometer', 2000),
      ('Schild Wild auf 2 Kilometer', 2000),
      ('Schild Wild auf einen Kilometer', 1000),
      ('Wildwechselschild 500 Meter', 500),
    ]) {
      expect(parseVoiceCommand(heard), Lasting(wild, meters), reason: heard);
    }
  });

  test('a limit with a length', () {
    for (final (heard, meters) in const [
      ('Tempo 80 für 2 Kilometer', 2000),
      ('Tempo 80 auf 2 Kilometer', 2000),
      ('Tempo 80, 2 Kilometer', 2000),
      ('Tempo 80 für 800 Meter', 800),
      ('Tempolimit auf 80 für 2 km', 2000),
    ]) {
      expect(parseVoiceCommand(heard), Lasting(const SetLimit(80), meters), reason: heard);
    }
    const hours = SetLimit(80, TimeWindow(360, 1320));
    for (final heard in const [
      'Tempo 80 für 2 Kilometer Uhrzeit 6 bis 22',
      'Tempo 80 Uhrzeit 6 bis 22, 2 Kilometer',
      'Tempo 80 von 6 bis 22 Uhr auf 2 Kilometer',
    ]) {
      expect(parseVoiceCommand(heard), const Lasting(hours, 2000), reason: heard);
    }
  });

  test('together with "minus"', () {
    for (final heard in const ['Tempo 80 für 2 Kilometer minus 20 Meter', 'Tempo 80 minus 20 Meter für 2 Kilometer']) {
      expect(parseVoiceCommand(heard), const SetBack(Lasting(SetLimit(80), 2000), 20), reason: heard);
    }
    expect(parseVoiceCommand('Schild Wild 1,2 Kilometer minus 30 Meter'), const SetBack(Lasting(wild, 1200), 30));
  });

  test('a length alone', () {
    expect(parseVoiceCommand('800 Meter'), const Lasting(null, 800));
    expect(parseVoiceCommand('für 2 Kilometer'), const Lasting(null, 2000));
    expect(const Lasting(null, 30).fits, isFalse);
    expect(const Lasting(null, 50).fits, isTrue);
    expect(const Lasting(null, 20000).fits, isTrue);
    expect(const Lasting(null, 25000).fits, isFalse);
  });

  test('a distance is no length and a length no limit', () {
    for (final heard in const [
      'Baustelle 2 Kilometer voraus',
      'Baustelle in 2 Kilometern',
      'in 200 Metern',
      'Schild Stopp in 200 Metern',
      'Tempo 80 minus 20 Meter',
      'minus 20 Meter',
      'Tempo 80 Kilometer',
      'Tempo 50 km h',
      '2 Kilometer',
    ]) {
      final c = parseVoiceCommand(heard);
      expect(c is Lasting && c.sign != null, isFalse, reason: '$heard: $c');
    }
    expect(parseVoiceCommand('Baustelle 2 Kilometer voraus'), const RoadworksAhead(2000));
    expect(parseVoiceCommand('Tempo 80 minus 20 Meter'), const SetBack(SetLimit(80), 20));
    expect(parseVoiceCommand('Tempo 80 Kilometer'), const SetLimit(80));
    expect(parseVoiceCommand('2000 Meter'), isNot(isA<SetLimit>()));
    expect(parseVoiceCommand('Tempo 80 für'), const SetLimit(80));
  });

  test('what Navi says is no command for a sign or a limit', () {
    for (final m in const [50, 800, 1200, 2000, 20000]) {
      for (final said in [
        LengthTexts.said('Wildwechsel', m),
        LengthTexts.limitSaid(80, m),
        LengthTexts.limitSaid(80, m, '6 bis 22'),
        LengthTexts.badSpoken,
      ]) {
        final c = parseVoiceCommand(said);
        expect(c == null || (c is Lasting && c.sign == null), isTrue, reason: '$said: $c');
      }
    }
  });
}
