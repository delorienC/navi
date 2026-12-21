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
}
