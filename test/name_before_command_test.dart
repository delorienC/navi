import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';

/// "Navi" may stand before every command, and never has to.
void main() {
  const commands = [
    'Tempo 60',
    'Tempo 80 minus 20',
    'Tempo 60 rechts',
    'Tempolimit Ende',
    'Tempo 50 löschen',
    'Baustelle 60',
    'Baustelle 2 Kilometer voraus',
    'keine Baustelle mehr',
    'Ortschaft',
    'Ortschaft Ende',
    'Ende Ortschaft',
    'Rollsplitt',
    'rollsplitt-30',
    'Schild Ampel',
    'Korrektur Schild Stopp',
    'keine Ampel',
    'Vorfahrtstraße löschen',
    'Schild löschen',
    'Wildwechsel 800 Meter',
    'Stau',
    'Sperrung',
    'zurück',
    'Uhrzeit 6 bis 22',
    'hörst du mich',
    'Spielemodus aus',
    'minus 20 Meter',
  ];

  test('with the name every command means the same', () {
    for (final s in commands) {
      final want = '${parseVoiceCommand(s)}';
      expect(want, isNot('null'), reason: s);
      for (final name in ['Navi', 'Navi,', 'navy', 'Hallo Navi', 'Hey Navi,']) {
        expect('${parseVoiceCommand('$name $s')}', want, reason: '$name $s');
      }
    }
  });

  test('several signs in one breath', () {
    expect('${severalCommands('Navi Tempo 70 Rollsplitt')}', '${severalCommands('Tempo 70 Rollsplitt')}');
    expect(severalCommands('Navi Tempo 70 Rollsplitt'), hasLength(2));
  });

  test('a pause after the name', () {
    final c = SentenceCollector();
    c.result('Navi', isFinal: false);
    expect(parseVoiceCommand(c.settled()!), isNull);
    c.result('Navi Rollsplitt', isFinal: false);
    expect('${parseVoiceCommand(c.settled()!)}', '${parseVoiceCommand('Rollsplitt')}');
  });

  test('the name alone or in talk is no command', () {
    for (final s in ['Navi', 'Hallo Navi', 'das Navi spinnt', 'Navi ist toll', 'mein Navi Rollsplitt']) {
      expect(parseVoiceCommand(s), isNull, reason: s);
    }
  });
}
