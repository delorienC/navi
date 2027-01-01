import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/seen_questions.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/texts_camera.dart';

import 'support/north_drive.dart';

const Seen tempo30 = (kmh: 30, sign: null), tempo50 = (kmh: 50, sign: null);

/// The phone cannot be reached while driving: what the camera tells is answered by voice.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the words', () {
    test('alone, doubled or after the name they are an answer', () {
      for (final s in ['Ja', 'ja.', 'Richtig', 'gilt', 'Ja, richtig', 'Navi, ja', 'hey Navi ja']) {
        expect(parseVoiceCommand(s), const Answer(true), reason: s);
      }
      for (final s in ['Nein', 'Falsch', 'nein, falsch', 'Navi, falsch']) {
        expect(parseVoiceCommand(s), const Answer(false), reason: s);
      }
    });

    test('in talk or mixed they are none, and commands stay commands', () {
      for (final s in ['ja nein', 'ja ja ja', 'das ist falsch', 'ja genau', 'ja in 300 Meter', 'nein minus 20 Meter']) {
        expect(parseVoiceCommand(s), isNull, reason: s);
      }
      expect(parseVoiceCommand('ja Tempo 50'), const SetLimit(50));
      expect(severalCommands('ja Tempo 50'), isNull);
    });
  });

  group('which message is meant', () {
    final t0 = DateTime(2027);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
    SeenQuestion asked(int ms) => SeenQuestion(at(ms), 0, yes: () async {}, no: () async {}, enters: true);

    test('the one on the screen, but not if it has only just come', () {
      final q = SeenQuestions(), a = asked(0);
      q.next(a, at(0));
      expect(q.take(at(1400), at(900)), isNull);
      expect(q.take(at(2000), at(1100)), a);
      expect(q.take(at(2100), at(1100)), isNull, reason: 'answered');
    });

    test('the one that stood there when the driver began, though it has gone or another came', () {
      final q = SeenQuestions(), a = asked(0), b = asked(8000);
      q.next(a, at(0));
      q.next(b, at(8000));
      expect(q.take(at(9200), at(7900)), a);
      expect(a.replaced, isTrue);
      expect(q.take(at(10200), at(9500)), b);
    });

    test('too late is too late', () {
      final q = SeenQuestions()..next(asked(0), at(0));
      q.ends(at(8000));
      expect(q.take(at(9500), at(8200)), isNull);
    });

    test('talk that began long ago does not hide the answer', () {
      final q = SeenQuestions(), a = asked(10000);
      q.next(a, at(10000));
      expect(q.take(at(14000), at(2000)), a);
    });
  });

  group('on the road', () {
    /// A drive with the microphone on.
    void drive(void Function(NaviController c, NorthDrive d, FakeAsync a) body) => northDrive((c, d, a) {
      c.mic.enable(announce: false);
      a.flushMicrotasks();
      d.to(400);
      body(c, d, a);
    });

    void say(NorthDrive d, FakeAsync a, String words) {
      d.speech
        ..hearing(true)
        ..say(words)
        ..hearing(false);
      a.flushMicrotasks();
    }

    test('"falsch" takes back what was put in, what held before holds again', () {
      drive((c, d, a) {
        c.mic.enterSeen(tempo50);
        a.flushMicrotasks();
        d.to(600);
        c.mic.enterSeen(tempo30);
        a.flushMicrotasks();
        d.to(640);
        expect(c.limits.shownLimit, 30);
        say(d, a, 'Falsch');
        expect((c.limits.shownLimit, c.mic.banner), (50, 'Zurückgenommen: Tempo 30'));
      });
    });

    test('"richtig" keeps it', () {
      drive((c, d, a) {
        c.mic.enterSeen(tempo30);
        a.flushMicrotasks();
        d.to(440);
        say(d, a, 'richtig');
        expect((c.limits.shownLimit, c.mic.banner), (30, 'Bleibt: Tempo 30'));
      });
    });

    test('a question: "ja" puts the sign in, "nein" does not and nobody asks again', () {
      drive((c, d, a) {
        c.mic.askSeen(tempo30, glimpsed: true);
        d.to(440);
        say(d, a, 'Ja');
        expect((c.limits.shownLimit, c.mic.banner), (30, 'Eingetragen: Tempo 30'));
      });
      drive((c, d, a) {
        var refused = 0;
        c.mic.askSeen(tempo30, plate: (kind: PlateKind.wet, value: 0), no: () => refused++);
        expect(c.mic.banner, 'Bei Nässe 30. Eintragen?');
        d.to(440);
        say(d, a, 'nein');
        expect(c.limits.shownLimit, isNot(30));
        expect((c.mic.banner, refused), ('Nicht eingetragen', 1));
      });
    });

    test('"ja" heard wrongly can still be taken back', () {
      drive((c, d, a) {
        c.mic.askSeen(tempo30, glimpsed: true);
        d.to(440);
        say(d, a, 'Ja');
        d.to(480);
        say(d, a, 'Falsch');
        expect(c.limits.shownLimit, isNot(30));
      });
    });

    test('with nothing told, or something that was only read, the words do nothing', () {
      drive((c, d, a) {
        c.limits.tapSign(50);
        say(d, a, 'Nein');
        expect((c.limits.shownLimit, c.mic.banner), (50, null));
        c.mic.tellRead('Tempo 30', tempo30, known: false);
        d.to(440);
        say(d, a, 'Ja');
        expect((c.limits.shownLimit, c.mic.banner), (50, 'Tempo 30'));
      });
    });

    test('a late "ja" does not replace a newer sign', () {
      drive((c, d, a) {
        c.mic.askSeen(tempo50, glimpsed: true);
        d.to(440);
        d.speech.hearing(true); // the driver begins to speak
        c.mic.enterSeen(tempo30);
        a.flushMicrotasks();
        d.speech.say('Ja');
        a.flushMicrotasks();
        expect((c.limits.shownLimit, c.mic.banner), (30, 'Kamera: Tempo 30'));
      });
    });

    test('a late "falsch" for an older sign leaves the newer limit alone', () {
      drive((c, d, a) {
        c.limits.tapSign(100);
        d.to(440);
        c.mic.enterSeen((kmh: 70, sign: null));
        a.flushMicrotasks();
        d.to(480);
        d.speech.hearing(true); // the driver begins to speak
        c.mic.enterSeen(tempo50);
        a.flushMicrotasks();
        d.speech.say('Falsch');
        a.flushMicrotasks();
        expect((c.limits.shownLimit, c.mic.banner, c.mic.bannerSeen), (50, 'Kamera: Tempo 50', true));
      });
    });

    test('an answer to an older message does not take the newer one from the screen', () {
      drive((c, d, a) {
        var refused = 0;
        c.mic.askSeen(tempo50, glimpsed: true, no: () => refused++);
        d.to(440);
        d.speech.hearing(true);
        c.mic.enterSeen(tempo30);
        a.flushMicrotasks();
        d.speech.say('Nein');
        a.flushMicrotasks();
        expect((refused, c.limits.shownLimit, c.mic.banner), (1, 30, 'Kamera: Tempo 30'));
      });
      drive((c, d, a) {
        c.mic.enterSeen(tempo50);
        a.flushMicrotasks();
        d.to(440);
        d.speech.hearing(true);
        c.mic.askSeen(tempo30, glimpsed: true);
        d.speech.say('Falsch');
        a.flushMicrotasks();
        expect((c.limits.shownLimit, c.mic.bannerAsks), (null, tempo30));
      });
    });

    test('two questions shortly after each other each get their "nein"', () {
      drive((c, d, a) {
        final refused = <int>[];
        for (final what in [tempo50, tempo30]) {
          c.mic.askSeen(what, glimpsed: true, no: () => refused.add(what.kmh!));
          d.to(d.driven + 40);
          say(d, a, 'Nein');
        }
        expect(refused, [50, 30]);
      });
    });
  });

  test('what is read aloud never ends on a word that counts as an answer', () {
    for (final s in [
      CameraTexts.enteredSemantics(CameraTexts.entered('Tempo 30')),
      CameraTexts.enteredSemantics(CameraTexts.agreed('Tempo 30')),
      CameraTexts.glimpsedSemantics('Tempo 30'),
      CameraTexts.unsureSemantics('Tempo 30'),
      CameraTexts.wetSemantics('Tempo 30'),
    ]) {
      expect(parseVoiceCommand(s.split(' ').last), isNull, reason: s);
    }
  });
}
