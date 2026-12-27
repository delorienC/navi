import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/hearing_gate.dart';

void main() {
  test('after a command the next words are a new sentence', () {
    final g = HearingGate();
    expect(g.heard('Schild Ampel', isFinal: false), isTrue);
    expect(g.taken('Schild Ampel'), isTrue);
    expect(g.heard('Schild Ampel', isFinal: false), isFalse, reason: 'the recogniser repeats itself');
    expect(g.heard('Schild Ampel Schild Stopp', isFinal: false), isTrue);
  });

  test('half a sentence goes on', () {
    final g = HearingGate();
    for (final half in ['Schild', 'Tempo 80 minus', 'Tempo']) {
      expect(g.heard(half, isFinal: false), isTrue);
      expect(g.taken(half), isFalse, reason: half);
      expect(g.heard(half, isFinal: false), isTrue);
    }
    expect(g.taken(null), isFalse);
  });

  test('a new listening may begin with the same words', () {
    final g = HearingGate()..heard('Ampel', isFinal: false);
    g.taken('Ampel');
    g.reset();
    expect(g.heard('Ampel', isFinal: false), isTrue);
    expect(g.heard('Ampel', isFinal: true), isFalse);
  });
}
