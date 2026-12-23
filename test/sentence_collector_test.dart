import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/sentence_collector.dart';

void main() {
  test('a final result is the sentence at once, and not again at the end', () {
    final c = SentenceCollector();
    expect(c.result('Tempolimit 4', isFinal: false), isNull);
    expect(c.result('Tempolimit 40', isFinal: true), 'Tempolimit 40');
    expect(c.ended(), isNull);
  });

  test('without a final result the words count once they settle', () {
    // seen in the emulator: "tempoli mit", then "Tempolimit 40", never final
    final c = SentenceCollector();
    c.result('tempoli mit', isFinal: false);
    c.result('Tempolimit 40', isFinal: false);
    c.result('', isFinal: false); // an empty one keeps the words
    expect(c.settled(), 'Tempolimit 40');
    expect(c.settled(), isNull);
    expect(c.ended(), isNull);
  });

  test('in one long listening only the words after the taken ones count', () {
    final c = SentenceCollector();
    c.result('blabla Sonnenbrille', isFinal: false);
    expect(c.settled(), 'blabla Sonnenbrille');
    c.result('blabla Sonnenbrille Tempolimit 40', isFinal: false);
    expect(c.settled(), 'Tempolimit 40');
    c.result('blabla Sonnenbrille Tempolimit 40 Stau', isFinal: false);
    expect(c.ended(), 'Stau');
  });

  test('without a final result the last words count when listening ends', () {
    final c = SentenceCollector();
    c.result('Baustelle 70', isFinal: false);
    expect(c.ended(), 'Baustelle 70');
    expect(c.ended(), isNull);
  });

  test('nothing heard gives nothing', () {
    final c = SentenceCollector();
    expect(c.result('', isFinal: true), isNull);
    expect(c.settled(), isNull);
    expect(c.ended(), isNull);
  });

  group('a sentence cut too early is made whole again', () {
    test('"Tempolimit 5" settles, then "Tempolimit 50": the whole phrase, not "0"', () {
      final c = SentenceCollector();
      c.result('Tempolimit 5', isFinal: false);
      expect(c.settled(), 'Tempolimit 5');
      c.result('Tempolimit 50', isFinal: false);
      expect(c.settled(), 'Tempolimit 50');
      expect(c.ended(), isNull);
    });

    test('"Tempolimit" settles, then "Tempolimit 50": the whole phrase, not "50"', () {
      final c = SentenceCollector();
      c.result('Tempolimit', isFinal: false);
      expect(c.settled(), 'Tempolimit');
      c.result('Tempolimit 50', isFinal: false);
      expect(c.ended(), 'Tempolimit 50');
    });

    test('earlier talk stays out of the phrase', () {
      final c = SentenceCollector();
      c.result('blabla', isFinal: false);
      expect(c.settled(), 'blabla');
      c.result('blabla Tempolimit', isFinal: false);
      expect(c.settled(), 'Tempolimit');
      c.result('blabla Tempolimit 50', isFinal: false);
      expect(c.ended(), 'Tempolimit 50');
    });

    test('a new word after a full number is a new sentence, not a correction', () {
      final c = SentenceCollector();
      c.result('Tempolimit 50', isFinal: false);
      expect(c.settled(), 'Tempolimit 50');
      c.result('Tempolimit 50 Stau', isFinal: false);
      expect(c.ended(), 'Stau');
    });

    test('a final result after a cut sentence is whole too', () {
      final c = SentenceCollector();
      c.result('Tempolimit 5', isFinal: false);
      c.settled();
      expect(c.result('Tempolimit 50', isFinal: true), 'Tempolimit 50');
    });
  });

  test('a limit or a sign said first and the distance after a pause: the whole sentence comes again', () {
    final c = SentenceCollector();
    c.result('Tempo 70', isFinal: false);
    expect(c.settled(), 'Tempo 70');
    c.result('Tempo 70 in 30 Meter', isFinal: false);
    expect(c.settled(), 'Tempo 70 in 30 Meter');
    final d = SentenceCollector();
    d.result('Ampel', isFinal: false);
    expect(d.settled(), 'Ampel');
    d.result('Ampel voraus', isFinal: false);
    expect(d.settled(), 'Ampel voraus');
    final e = SentenceCollector();
    e.result('Baustelle', isFinal: false);
    expect(e.settled(), 'Baustelle');
    e.result('Baustelle in 1500 Meter', isFinal: false);
    expect(e.settled(), 'Baustelle in 1500 Meter');
  });
}
