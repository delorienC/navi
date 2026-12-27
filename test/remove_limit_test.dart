import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/voice_command.dart';

import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/texts_signs.dart';

import 'support/north_drive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('"löschen", "weg" and "entfernen" work everywhere', () {
    for (final w in ['löschen', 'weg', 'entfernen']) {
      expect(parseVoiceCommand('Baustelle $w'), const RoadworksGone(), reason: w);
      expect(parseVoiceCommand('Tempolimit $w'), const RemoveLimit(), reason: w);
      expect(parseVoiceCommand('Tempo 50 $w'), const RemoveLimit(50), reason: w);
      expect(parseVoiceCommand('Steinschlag $w'), isA<RemoveSign>(), reason: w);
    }
    expect(parseVoiceCommand('Löschen'), const UndoLast());
    expect(parseVoiceCommand('Tempolimit Ende'), const LiftLimit());
    expect(parseVoiceCommand('Tempolimit 50 geändert'), const SetLimit(50));
    expect(parseVoiceCommand('Tempo 55 löschen'), isNot(isA<RemoveLimit>()));
  });

  /// Drives 500 m to 900 m with a 50 and lets it go there; then parks.
  void remember(NaviController c, NorthDrive d, FakeAsync a) {
    d.to(500);
    c.limits.tapSign(50);
    d.to(900);
    c.limits.release();
    a.elapse(const Duration(seconds: 1));
    d.park();
    expect(c.limits.savedTrails.map((t) => t.kmh), [50]);
  }

  test('the limit in force goes and is not remembered; "zurück" brings it back', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      c.limits.tapSign(50);
      d.to(700);
      d.now = d.now.add(SpeedWatchRemove.freshFor); // no longer fresh
      expect(actions.removeLimit(null), 50);
      expect(c.limits.own.active, isFalse);
      a.elapse(const Duration(seconds: 1));
      expect(c.limits.savedTrails, isEmpty);
      actions.undo();
      a.elapse(const Duration(seconds: 1));
      expect(c.limits.own.sign, 50);
    });
  });

  test('by voice, with a banner; the second time there is nothing left', () {
    northDrive((c, d, a) {
      c.mic.enable();
      a.flushMicrotasks();
      c.limits.tapSign(50);
      d.to(700);
      d.now = d.now.add(SpeedWatchRemove.freshFor);
      d.speech.say('Tempolimit löschen');
      a.elapse(const Duration(seconds: 1));
      expect(c.mic.banner, SignNames.limitRemovedBanner(50));
      expect(c.limits.own.active, isFalse);
      d.to(900);
      d.speech.say('Tempolimit löschen');
      a.elapse(const Duration(seconds: 1));
      expect(c.mic.banner, SignNames.limitNoneBanner);
    });
  });

  test('a pause inside the sentence; "löschen" after a whole one takes it back', () {
    String? after(String first, String whole) {
      final s = SentenceCollector();
      s.result(first, isFinal: false);
      s.settled();
      s.result(whole, isFinal: false);
      return s.settled();
    }

    expect(after('Tempo 50', 'Tempo 50 weg'), 'Tempo 50 weg');
    expect(parseVoiceCommand(after('Tempolimit', 'Tempolimit löschen')!), const RemoveLimit());
    expect(after('Tempo 50', 'Tempo 50 löschen'), 'löschen');
  });

  test('a remembered limit goes for good, on the next drive nothing is left', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      remember(c, d, a);
      d.restart();
      d.to(600);
      expect(c.limits.own.sign, 50);
      expect(actions.removeLimit(50), 50);
      a.elapse(const Duration(seconds: 1));
      expect(c.limits.savedTrails, isEmpty);
      d.to(800);
      expect(c.limits.own.active, isFalse);
      actions.undo();
      a.elapse(const Duration(seconds: 1));
      expect(c.limits.savedTrails.map((t) => t.kmh), contains(50));
    });
  });

  test('another value, another place, the other direction: nothing goes', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c);
      remember(c, d, a);
      d.restart();
      d.to(260);
      expect(actions.removeLimit(null), isNull); // 240 m before it
      d.to(600);
      expect(actions.removeLimit(70), isNull);
      for (var i = 0; i < 40; i++) {
        d.now = d.now.add(const Duration(seconds: 1));
        c.applyPosition(LatLng(c.me!.latitude - 0.0002, 10), speed: 22, accuracy: 5, heading: 180, time: d.now);
      }
      c.limits.own.clear();
      expect(actions.removeLimit(null), isNull);
      expect(c.limits.savedTrails.map((t) => t.kmh), contains(50));
    });
  });
}
