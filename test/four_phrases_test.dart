import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/texts_town.dart';

import 'support/north_drive.dart';

const _school = SetLimit(30, TimeWindow(420, 1200));

/// What was said on a test drive and Navi heard but did not know.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('"Ende Ortschaft" is the end, also with a limit', () {
    for (final s in ['Ende Ortschaft', 'Ende der Ortschaft', 'Ortschaftende']) {
      expect(parseVoiceCommand(s), isA<EndTown>(), reason: s);
    }
    expect(severalCommands('Ende Ortschaft Tempo 70'), const [EndTown(), SetLimit(70)]);
    expect(parseVoiceCommand('Ortschaft'), isA<StartTown>());
    expect(parseVoiceCommand('Ende'), isNull);
  });

  test('a limit with hours needs no "Tempo"', () {
    for (final s in [
      '30 von 7 bis 20 Uhr',
      '30 von 7 Uhr bis 20 Uhr',
      '30 von 7 bis 20:00 Uhr',
      'Schild 30 von 7 bis 20 Uhr',
    ]) {
      expect(parseVoiceCommand(s), _school, reason: s);
    }
  });

  test('numbers in talk stay talk', () {
    for (final s in [
      '30',
      '30 von 7',
      'von 7 bis 20 Uhr',
      '35 von 7 bis 20 Uhr',
      '30 von 7 bis 20',
      '30 von 40 bis 50 Uhr',
      'ist heute um 8:32 Uhr',
      'wir waren 30 von 7 bis 20 Uhr',
      '30 Leute von 7 bis 20 Uhr',
    ]) {
      expect(parseVoiceCommand(s), isNull, reason: s);
      expect(severalCommands(s), isNull, reason: s);
    }
  });

  test('signs and a limit with hours in one breath', () {
    for (final s in ['Kinder Vorfahrtstraße 30 von 7 Uhr bis 20 Uhr', 'Kinder Vorfahrtstraße 30 von 7 bis 20 Uhr']) {
      expect(severalCommands(s), const [
        _school,
        ReportSigns([SignKind.children, SignKind.priorityRoad]),
      ], reason: s);
    }
  });

  test('"Ortschaft löschen", with and without "Korrektur"', () {
    for (final w in ['löschen', 'weg', 'entfernen']) {
      expect(parseVoiceCommand('Ortschaft $w'), const RemoveTown(), reason: w);
      expect(parseVoiceCommand('Korrektur Ortschaft Ende $w'), const RemoveTown(end: true), reason: w);
    }
    expect(parseVoiceCommand('Korrektur, Ortschaften löschen'), const RemoveTown());
    expect(parseVoiceCommand('Löschen'), isA<UndoLast>());
  });

  test('a pause inside the sentence', () {
    String? after(String first, String whole) {
      final s = SentenceCollector();
      s.result(first, isFinal: false);
      s.settled();
      s.result(whole, isFinal: false);
      return s.settled();
    }

    expect(after('Ende', 'Ende Ortschaft'), 'Ende Ortschaft', reason: '"Ortschaft" alone would begin a town');
    expect(after('30', '30 von 7 bis 20 Uhr'), '30 von 7 bis 20 Uhr');
    expect(after('30 von 7 bis 20', '30 von 7 bis 20 Uhr'), '30 von 7 bis 20 Uhr');
    expect(after('Ortschaft', 'Ortschaft weg'), 'Ortschaft weg');
    expect(after('Ortschaft Ende', 'Ortschaft Ende Tempo 70'), 'Tempo 70');
  });

  test('a wrong end goes, once it is no longer fresh: the town goes on, "zurück" restores it', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.startTown();
      d.to(600);
      actions.endTown();
      d.to(800);
      d.now = d.now.add(SpeedWatchRemove.freshFor);
      expect(actions.removeTown(end: true), isFalse);
      expect(c.limits.townGates, hasLength(1));
      expect(c.limits.inTown, isTrue);
      expect(c.limits.own.sign, 50);
      actions.undo();
      a.flushMicrotasks();
      expect(c.limits.townGates, hasLength(2));
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.sign, liftSign);
    });
  });

  test('a limit set after the wrong end stays', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.startTown();
      d.to(600);
      actions.endTown();
      actions.setLimit(70);
      d.to(700);
      d.now = d.now.add(SpeedWatchRemove.freshFor);
      actions.removeTown(end: true);
      expect(c.limits.own.sign, 70);
      expect(c.limits.inTown, isTrue);
    });
  });

  test('by voice: a wrong beginning goes with its 50 and is not there on the next drive', () {
    northDrive((c, d, a) {
      c.mic.enable();
      a.flushMicrotasks();
      d.speech.say('Ortschaft');
      a.elapse(const Duration(seconds: 1));
      expect(c.limits.own.sign, 50);
      d.to(700);
      d.now = d.now.add(SpeedWatchRemove.freshFor);
      d.speech.say('Korrektur Ortschaft löschen');
      a.elapse(const Duration(seconds: 1));
      expect(c.mic.banner, TownTexts.removedBanner);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.active, isFalse);
      expect(c.limits.townGates, isEmpty);
      d.to(900);
      d.speech.say('Ortschaft löschen');
      a.elapse(const Duration(seconds: 1));
      expect(c.mic.banner, TownTexts.removeNoneBanner);
      d.park();
      expect(c.limits.savedTrails, isEmpty);
      d.restart();
      d.to(600);
      expect(c.limits.own.active, isFalse);
    });
  });

  test('a border of an old drive goes when the car is at it, not far away', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      actions.startTown(); // at 400
      d.to(700);
      actions.endTown();
      d.park();
      d.restart();
      d.to(100);
      expect(actions.removeTown(end: false), isNull);
      d.to(460);
      expect(c.limits.inTown, isTrue);
      expect(actions.removeTown(end: false), isTrue);
      expect(c.limits.inTown, isFalse);
      expect(c.limits.own.active, isFalse);
      expect(c.limits.townGates, hasLength(1));
      expect(actions.removeTown(end: true), isNull, reason: 'the end is 240 m ahead');
    });
  });
}
