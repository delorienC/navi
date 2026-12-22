import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_timed.dart';

const _day = TimeWindow(360, 1320);

void main() {
  group('Tempo with hours', () {
    test('the usual forms', () {
      for (final s in [
        'Tempo 80 Uhrzeit 6 bis 22',
        'Tempo 80, Uhrzeit 6 bis 22',
        'Tempolimit 80 Uhrzeit 6 bis 22 Uhr',
        'Tempo 80 von 6 bis 22 Uhr',
        'Tempo 80 6 bis 22 Uhr',
        'Tempo 80 6-22 Uhr',
        'Tempo 80 6 22 Uhr',
        'Tempo achtzig Uhrzeit sechs bis zweiundzwanzig',
      ]) {
        final c = parseVoiceCommand(s);
        expect(c, const SetLimit(80, _day), reason: s);
      }
    });

    test('over midnight and half hours', () {
      expect(parseVoiceCommand('Tempo 50 Uhrzeit 22 bis 6'), const SetLimit(50, TimeWindow(1320, 360)));
      expect(parseVoiceCommand('Tempo 60 von 6:30 bis 22 Uhr'), const SetLimit(60, TimeWindow(390, 1320)));
      expect(parseVoiceCommand('Tempo 60 von 6 Uhr 30 bis 22 Uhr 30'), const SetLimit(60, TimeWindow(390, 1350)));
      expect(parseVoiceCommand('Tempo 60 Uhrzeit 20 bis 24'), const SetLimit(60, TimeWindow(1200, 0)));
    });

    test('with "minus 20 Meter" the sign moves back and keeps its hours', () {
      expect(parseVoiceCommand('Tempo 80 Uhrzeit 6 bis 22 minus 20 Meter'),
          const SetBack(SetLimit(80, _day), 20));
      expect(parseVoiceCommand('Tempo 80 6-22 Uhr minus 20 Meter'), const SetBack(SetLimit(80, _day), 20));
    });

    test('the plain limit is unchanged', () {
      expect(parseVoiceCommand('Tempo 80'), const SetLimit(80));
      expect(parseVoiceCommand('Tempolimit 80 km/h'), const SetLimit(80));
    });

    test('the numbers of the hours never make a limit', () {
      for (final s in [
        '6 bis 22 Uhr',
        'Uhrzeit 6 bis 22',
        'Tempo 6 bis 22 Uhr',
        'Tempo 20 bis 22 Uhr',
        'Tempo Uhrzeit 6 bis 22',
        'um 20 Uhr',
        '80 6-22 Uhr',
      ]) {
        final c = parseVoiceCommand(s);
        expect(c is SetLimit, isFalse, reason: s);
      }
    });

    test('a value that is no sign stays rejected, hours or not', () {
      expect(parseVoiceCommand('Tempo 85 Uhrzeit 6 bis 22'), const RejectedLimit());
    });

    test('hours that cannot be read are told, a sentence not finished is waited for', () {
      expect(parseVoiceCommand('Tempo 80 Uhrzeit 25 bis 30'), const TimeNotHeard());
      expect(parseVoiceCommand('Tempo 80 Uhrzeit 6 bis 6'), const TimeNotHeard());
      expect(parseVoiceCommand('Tempo 80 Uhrzeit'), isNull);
      expect(parseVoiceCommand('Tempo 80 Uhrzeit 6 bis'), isNull);
      expect(parseVoiceCommand('Tempo 80 von 6'), isNull);
    });

    test('Navi\'s own announcements are no command', () {
      for (final s in [
        TimedTexts.spoken(80, _day),
        TimedTexts.spoken(80, const TimeWindow(1320, 390)),
        TimedTexts.nowOffSpoken(80),
        TimedTexts.notHeardSpoken,
        TimedTexts.nowOn(80),
        TimedTexts.nowOff(80),
        TimedTexts.semantics(80, _day),
        TimedTexts.nowOffBanner(80, _day),
        TimedTexts.banner(80, _day),
      ]) {
        expect(parseVoiceCommand(s), isNull, reason: s);
      }
    });
  });

  group('hours as a sentence of their own', () {
    test('only with the word Uhrzeit', () {
      expect(parseVoiceCommand('Uhrzeit 6 bis 22'), const AddHours(_day));
      expect(parseVoiceCommand('Uhrzeit von 22 bis 6 Uhr'), const AddHours(TimeWindow(1320, 360)));
      expect(parseVoiceCommand('6 bis 22 Uhr'), isNull);
      expect(parseVoiceCommand('Uhrzeit'), isNull);
      expect(parseVoiceCommand('Uhrzeit 6 bis'), isNull);
      expect(parseVoiceCommand('Uhrzeit 25 bis 30'), isNull);
    });

    test('with "minus 20 Meter" behind them', () {
      expect(parseVoiceCommand('Uhrzeit 6 bis 22 minus 20 Meter'), const SetBack(AddHours(_day), 20));
    });
  });

  group('a pause inside the sentence', () {
    test('after "Uhrzeit" and after "bis" the sentence goes on as one', () {
      final c = SentenceCollector();
      c.result('Tempo 80 Uhrzeit', isFinal: false);
      expect(c.settled(), 'Tempo 80 Uhrzeit');
      c.result('Tempo 80 Uhrzeit 6 bis', isFinal: false);
      expect(c.settled(), 'Tempo 80 Uhrzeit 6 bis');
      c.result('Tempo 80 Uhrzeit 6 bis 22 Uhr', isFinal: false);
      expect(c.settled(), 'Tempo 80 Uhrzeit 6 bis 22 Uhr', reason: 'the whole phrase again');
    });
  });
}
