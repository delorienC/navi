import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/echo_guard.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_ahead.dart';

AheadSpot limit(double along, {int kmh = 50, String key = 'a'}) =>
    AheadSpot(key, AheadKind.limit, along, kmh: kmh);

double ms(double kmh) => kmh / 3.6;

void main() {
  group('distance by speed', () {
    test('up to 60 km/h 100 m, up to 100 km/h 200 m, above 500 m', () {
      for (final (kmh, trigger) in [(30.0, 100.0), (60.0, 100.0), (80.0, 200.0), (100.0, 200.0), (130.0, 500.0)]) {
        final t = AheadTracker();
        t.update(along: 0, speedMs: ms(kmh), spots: const []);
        expect(t.trigger, trigger, reason: '$kmh km/h');
      }
    });

    test('the step does not flicker at a border', () {
      final t = AheadTracker();
      t.update(along: 0, speedMs: ms(70), spots: const []);
      expect(t.trigger, 200);
      for (final kmh in [58.0, 62.0, 57.0, 64.0]) {
        t.update(along: 0, speedMs: ms(kmh), spots: const []);
        expect(t.trigger, 200, reason: '$kmh stays');
      }
      t.update(along: 0, speedMs: ms(50), spots: const []);
      expect(t.trigger, 100);
      t.update(along: 0, speedMs: ms(62), spots: const []);
      expect(t.trigger, 100);
    });
  });

  group('one hint per place', () {
    test('it comes at the step distance and only then', () {
      final t = AheadTracker();
      var u = t.update(along: 0, speedMs: ms(50), spots: [limit(300)]);
      expect(u.say, isNull);
      expect(u.shown, isEmpty);
      u = t.update(along: 190, speedMs: ms(50), spots: [limit(300)]);
      expect(u.say, isNull); // 110 m: still outside 100 m
      u = t.update(along: 200, speedMs: ms(50), spots: [limit(300)]);
      expect(u.say!.spoken, 'Höchstens 50 in 100 Metern');
      expect(u.shown.single.distance, 100);
    });

    test('said once, not again when the step changes or the car slows', () {
      final t = AheadTracker();
      final said = <String>[];
      for (final (along, kmh) in [(0.0, 90.0), (100.0, 90.0), (110.0, 40.0), (150.0, 40.0), (190.0, 90.0)]) {
        final u = t.update(along: along, speedMs: ms(kmh), spots: [limit(300)]);
        if (u.say != null) said.add(u.say!.spoken);
      }
      expect(said, ['Höchstens 50 in 200 Metern']);
    });

    test('first seen closer than the step: the real distance is named', () {
      final t = AheadTracker();
      final u = t.update(along: 540, speedMs: ms(130), spots: [limit(640)]);
      expect(u.say!.spokenMeters, 100);
      final u2 = AheadTracker().update(along: 580, speedMs: ms(30), spots: [limit(640)]);
      expect(u2.say!.spokenMeters, 60);
      expect(u2.say!.shownMeters, 60);
    });

    test('rounding: voice 10 m under 100 m else 50 m, strip 10 m', () {
      final h = AheadHint(limit(0), 163);
      expect(h.spokenMeters, 150);
      expect(h.shownMeters, 160);
      expect(AheadHint(limit(0), 3).shownMeters, 10);
      expect(AheadHint(limit(0), 84).spokenMeters, 80);
    });

    test('gone after the place, never again on this drive', () {
      final t = AheadTracker();
      t.update(along: 250, speedMs: ms(50), spots: [limit(300)]);
      var u = t.update(along: 301, speedMs: ms(50), spots: [limit(300)]);
      expect(u.shown, isEmpty);
      u = t.update(along: 290, speedMs: ms(50), spots: [limit(300)]);
      expect(u.say, isNull);
      expect(u.shown, isEmpty);
    });

    test('a new drive says it again', () {
      final t = AheadTracker();
      t.update(along: 250, speedMs: ms(50), spots: [limit(300)]);
      t.reset();
      expect(t.update(along: 250, speedMs: ms(50), spots: [limit(300)]).say, isNotNull);
    });

    test('voice off: shown, not said', () {
      final u = AheadTracker().update(along: 250, speedMs: ms(50), spots: [limit(300)], speak: (_) => false);
      expect(u.say, isNull);
      expect(u.shown, hasLength(1));
    });
  });

  group('a turn comes first', () {
    test('while the voice is busy the hint waits, then is said', () {
      final t = AheadTracker();
      var u = t.update(along: 210, speedMs: ms(80), spots: [limit(400)], busy: true);
      expect(u.say, isNull);
      expect(u.shown, hasLength(1));
      u = t.update(along: 230, speedMs: ms(80), spots: [limit(400)]);
      expect(u.say!.spokenMeters, 150);
    });

    test('never made up once closer than half the step', () {
      final t = AheadTracker();
      t.update(along: 210, speedMs: ms(80), spots: [limit(400)], busy: true);
      final u = t.update(along: 305, speedMs: ms(80), spots: [limit(400)]);
      expect(u.say, isNull);
      expect(u.shown, hasLength(1)); // still shown
    });
  });

  group('the voice never reads as a command', () {
    test('every announcement of every kind and distance gives no command', () {
      final texts = <String>[];
      for (final m in [...List.generate(10, (i) => 10 + i * 10), 100, 150, 200, 250, 300, 350, 400, 450, 500]) {
        for (var kmh = 10; kmh <= 130; kmh += 10) {
          texts.add(AheadTexts.speakLimit(kmh, m));
          texts.add(AheadTexts.speakRoadworksLimit(kmh, m));
        }
        texts..add(AheadTexts.speakLimitEnds(m))..add(AheadTexts.speakRoadworks(m))
          ..add(AheadTexts.speakClosure(m))..add(AheadTexts.speakJam(m));
      }
      for (final t in texts) {
        expect(parseVoiceCommand(t), isNull, reason: t);
      }
    });
  });

  group('echo guard', () {
    test('mutes while Navi speaks and a moment after', () {
      var now = DateTime(2026, 12, 22, 10);
      final g = EchoGuard(() => now);
      expect(g.muted, isFalse);
      g.spoke('Höchstens 50 in 200 Metern'); // 26 chars
      expect(g.muted, isTrue);
      now = now.add(const Duration(seconds: 4));
      expect(g.muted, isTrue);
      now = now.add(const Duration(seconds: 3));
      expect(g.muted, isFalse);
    });
  });
}
