import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_signs.dart';

import 'support/north_drive.dart';

/// "... löschen" means the old sign the car passes, never the one just said.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void wait(FakeAsync a) => a.elapse(const Duration(seconds: 1));
  List<int> kept(NaviController c) => [for (final t in c.limits.savedTrails) t.kmh]..sort();

  /// A drive that saves [kmh] from [from] to [to], then the next one begins.
  void old(NaviController c, NorthDrive d, FakeAsync a, int kmh, double from, double to) {
    d.to(from);
    c.limits.tapSign(kmh);
    d.to(to);
    c.limits.release();
    wait(a);
    d.park();
    d.restart();
  }

  test('a fresh limit stays, the old one just passed goes', () {
    northDrive((c, d, a) {
      c.mic.enable();
      a.flushMicrotasks();
      old(c, d, a, 50, 500, 800);
      d.to(900); // the old 50 lies 100 m behind
      d.speech.say('Tempo 70');
      wait(a);
      expect(c.limits.own.sign, 70);
      d.speech.say('hier Tempo löschen');
      wait(a);
      expect(c.mic.banner, SignNames.limitRemovedBanner(50));
      expect(c.limits.own.sign, 70);
      expect(kept(c), isEmpty);
      d.speech.say('zurück');
      wait(a);
      expect(c.limits.own.sign, 70);
      expect(kept(c), [50]);
    });
  });

  test('without an old one the fresh limit still stays', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.setLimit(70);
      d.to(500);
      expect(actions.removeLimit(null), isNull);
      expect(c.limits.own.sign, 70);
    });
  });

  test('an old limit far behind is not touched', () {
    northDrive((c, d, a) {
      old(c, d, a, 50, 500, 800);
      d.to(1300);
      expect(DriveActions(c).removeLimit(null), isNull);
      expect(kept(c), [50]);
    });
  });

  test('a lifting in the wrong place goes by its name', () {
    northDrive((c, d, a) {
      old(c, d, a, liftSign, 500, 800);
      d.to(600);
      final actions = DriveActions(c);
      expect(actions.removeLimit(null), isNull);
      expect(actions.removeLimit(-1), -1);
      wait(a);
      expect(kept(c), isEmpty);
    });
  });

  test('town: the old end just passed goes, the fresh one and its state stay', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.startTown(); // at 400
      d.to(700);
      actions.endTown();
      d.park();
      d.restart();
      d.to(800); // passed the old end at 700
      expect(c.limits.inTown, isFalse);
      actions.startTown();
      d.to(860);
      actions.endTown();
      d.to(900);
      expect(actions.removeTown(end: true), isFalse);
      expect([for (final g in c.limits.townGates) (g.at.latitude - 50) * 111195 ~/ 10], containsAll([40, 80, 86]));
      expect(c.limits.townGates, hasLength(3));
      expect(c.limits.inTown, isFalse, reason: 'the fresh end holds');
      expect(actions.removeTown(end: true), isNull, reason: 'the fresh end is not meant');
    });
  });

  test('signs: the old one behind goes, also at speed; the fresh one stays', () {
    northDrive((c, d, a) {
      final game = c.game;
      c.mic.enable();
      a.flushMicrotasks();
      game.add([SignKind.priorityRoad], NorthDrive.at(500), 0);
      a.flushMicrotasks();
      d.park();
      d.restart();
      d.to(800);
      d.speech.say('Vorfahrtstraße');
      wait(a);
      expect(game.signs, hasLength(2));
      d.speech.say('Vorfahrtstraße löschen'); // 300 m behind, at 72 km/h
      wait(a);
      expect(game.signs, hasLength(1));
      expect(game.signs.single.at.latitude, greaterThan(NorthDrive.at(700).latitude));
      d.speech.say('Vorfahrtstraße löschen');
      wait(a);
      expect(game.signs, hasLength(1));
    });
  });

  test('"Schild löschen" takes the old sign passed last', () {
    northDrive((c, d, a) {
      c.mic.enable();
      a.flushMicrotasks();
      c.game.add([SignKind.priorityRoad], NorthDrive.at(500), 0);
      c.game.add([SignKind.stop], NorthDrive.at(620), 0);
      a.flushMicrotasks();
      d.park();
      d.restart();
      d.to(700);
      d.speech.say('Schild löschen');
      wait(a);
      expect([for (final s in c.game.signs) s.kind], [SignKind.priorityRoad]);
    });
  });

  test('roadworks said just now stay, the old ones go', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.startRoadworks(null);
      expect(actions.roadworksGone(), isFalse);
      d.now = d.now.add(const Duration(minutes: 4));
      expect(actions.roadworksGone(), isTrue);
    });
  });

  test('other ways to say it', () {
    for (final (s, want) in [
      ('lösche Tempo 50', const RemoveLimit(50)),
      ('altes Tempo 50 löschen', const RemoveLimit(50)),
      ('Schild 50 löschen', const RemoveLimit(50)),
      ('Tempolimit Ende löschen', const RemoveLimit(-1)),
      ('Tempolimit gelöscht', const RemoveLimit()),
      ('Ortsschild löschen', const RemoveTown()),
      ('alte Ortschaft löschen', const RemoveTown()),
      ('alte Vorfahrtstraße löschen', const RemoveSign(SignKind.priorityRoad)),
      ('Schild löschen', const RemoveAnySign()),
      ('altes Schild hier löschen', const RemoveAnySign()),
      ('löschen', const UndoLast()),
      ('Tempolimit Ende', const LiftLimit()),
    ]) {
      expect(parseVoiceCommand(s), want, reason: s);
    }
    for (final s in ['das kannst du löschen', 'lösche das', 'Schild', 'wir müssen weg']) {
      expect(parseVoiceCommand(s), isNull, reason: s);
    }
  });
}
