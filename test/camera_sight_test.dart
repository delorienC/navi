import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_sight.dart';
import 'package:navi/logic/sign_sightings.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/sign_looks.dart';

void main() {
  void run(void Function(CameraSight s, FakeAsync a) body) => fakeAsync((a) {
    final s = CameraSight(() {}, () => a.getClock(DateTime(2026)).now());
    body(s, a);
    s.clear();
    expect(a.pendingTimers, isEmpty);
  });

  SignSighting seen(SignLook look, {int pictures = 2, Seen? what}) => SignSighting(look, DateTime(2026), null)
    ..pictures = pictures
    ..what = what;

  void wait(FakeAsync a, int ms) => a.elapse(Duration(milliseconds: ms));

  test('a sign that is being read is told for a moment at least', () {
    run((s, a) {
      final it = seen(sign(50));
      s.noticed(it);
      expect(s.state, CameraState.reading);
      wait(a, 300);
      it.what = (kmh: 50, sign: null);
      s.inView([it], const []);
      expect(s.state, CameraState.reading);
      wait(a, 1300);
      expect(s.state, CameraState.runs);
    });
  });

  test('it never tells for long that it reads', () {
    run((s, a) {
      final it = seen(sign(50));
      s.noticed(it);
      wait(a, 7900);
      s.inView([it], const []);
      expect(s.state, CameraState.reading);
      wait(a, 200);
      expect(s.state, CameraState.runs);
    });
  });

  test('a limit that went by unread is told, not one after the other', () {
    run((s, a) {
      s.inView(const [], [seen(sign(50))]);
      expect(s.state, CameraState.unread);
      wait(a, 3100);
      expect(s.state, CameraState.runs);
      s.inView(const [], [seen(sign(50))]);
      expect(s.state, CameraState.runs);
      wait(a, 7000);
      s.inView(const [], [seen(sign(50))]);
      expect(s.state, CameraState.unread);
    });
  });

  test('something in one picture only, or no ring, was no sign that was missed', () {
    run((s, a) {
      s.inView(const [], [seen(sign(50), pictures: 1), seen(shape(SeenSign.stop))]);
      expect(s.state, CameraState.runs);
    });
  });

  test('poor sight is told after a while, and good sight too', () {
    run((s, a) {
      void look(PoorSight? how, int seconds) {
        for (var i = 0; i < seconds * 4; i++) {
          s.picture(how);
          wait(a, 250);
        }
      }

      look(PoorSight.dark, 4);
      expect(s.poor, isNull);
      look(null, 1);
      look(PoorSight.dark, 4);
      expect(s.poor, isNull, reason: 'a bridge now and then');
      look(PoorSight.dark, 2);
      expect((s.poor, s.state), (PoorSight.dark, CameraState.poor));
      look(PoorSight.blurred, 1);
      expect(s.poor, PoorSight.blurred);
      look(null, 4);
      expect(s.poor, isNotNull);
      look(null, 2);
      expect(s.poor, isNull);
    });
  });

  test('what matters more is shown first', () {
    run((s, a) {
      for (var i = 0; i < 30; i++) {
        s.picture(PoorSight.dark);
        wait(a, 250);
      }
      s.inView(const [], [seen(sign(50))]);
      expect(s.state, CameraState.unread);
      s.noticed(seen(sign(80)));
      expect(s.state, CameraState.reading);
      s.sawAgain((kmh: 80, sign: null));
      expect((s.state, s.agrees?.kmh), (CameraState.agrees, 80));
      s.clear();
      expect(s.state, CameraState.runs);
    });
  });
}
