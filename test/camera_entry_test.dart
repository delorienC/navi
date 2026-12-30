import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/seen_signs.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/texts_camera.dart';

import 'support/fake_camera.dart';
import 'support/north_drive.dart';
import 'support/sign_looks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<SignLook> road;

  /// A drive with the camera on; [see] drives past what it is given, from 40 m before
  /// on, and 80 m further.
  void drive(
    void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch w, void Function(double at, SignLook) see)
    body, {
    bool game = false,
  }) {
    final camera = FakeCamera();
    road = [];
    northDrive((c, d, a) {
      c.game.setOn(game);
      final w = CameraWatch(camera, read: (_, _) async => road, now: () => a.getClock(DateTime(2026)).now())..attach(c);
      w.use(true);
      c.game.seeing = true;
      a.flushMicrotasks();
      body(c, d, a, w, (at, look) {
        d.to(at - 40);
        road = [look];
        d.to(at);
        road = [];
        d.to(at + 80);
        a.flushMicrotasks();
      });
      w.dispose();
      a.flushMicrotasks();
    });
  }

  test('a limit the camera reads holds as if it had been said, "Weg" brings back what held before', () {
    drive((c, d, a, w, see) {
      expect(c.mic.on, isFalse);
      see(700, sign(80));
      expect(c.limits.shownLimit, 80);
      expect(c.mic.banner, 'Kamera: Tempo 80');
      expect(c.mic.bannerSeen, isTrue);
      expect(c.mic.cue!.seen, isTrue);
      expect(c.tripInputs.entries.single.heard, CameraTexts.heard);
      expect(distanceMeters(c.limits.ownStart!, NorthDrive.at(715)), lessThan(15), reason: 'where the sign stands');
      a.elapse(const Duration(seconds: 9));
      expect(c.mic.banner, isNull);

      see(1100, sign(120));
      expect(c.limits.shownLimit, 120);
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.limits.shownLimit, 80);
      expect((c.mic.banner, c.mic.bannerSeen), (null, false));
    });
  });

  test('the limit that holds already is not put in again, the camera sign tells it', () {
    drive((c, d, a, w, see) {
      c.limits.tapSign(80);
      final inputs = c.tripInputs.entries.length;
      d.to(660);
      road = [sign(80)];
      d.to(700);
      road = [];
      while (w.agrees == null && d.c.me!.latitude < NorthDrive.at(800).latitude) {
        d.to((d.c.me!.latitude - 50) * 111195 + 20);
        a.flushMicrotasks();
      }
      expect(w.agrees, (kmh: 80, sign: null));
      expect(c.tripInputs.entries, hasLength(inputs));
      expect(c.mic.banner, isNull);
      a.elapse(const Duration(seconds: 2));
      expect(w.agrees, isNull);
    });
  });

  test('another sign stands in the list and on the map with the game off, without points', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.noOvertaking));
      expect(c.mic.banner, 'Kamera: Überholverbot');
      final saved = c.game.signs.single;
      expect(saved.kind, SignKind.noOvertaking);
      expect(distanceMeters(saved.at, NorthDrive.at(715)), lessThan(15));
      expect(c.game.spotsNear(NorthDrive.at(650), 0), hasLength(1));
      expect(c.game.points, 0);
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.game.signs, isEmpty);
    });
  });

  test('with the game on the camera earns no points, and none are taken', () {
    drive(game: true, (c, d, a, w, see) {
      see(700, shape(SeenSign.stop));
      see(1000, sign(80));
      expect(c.game.signs, hasLength(1));
      expect(c.game.points, 0);
      c.mic.rejectSeen();
      c.game.takeBack(c.game.signs);
      a.flushMicrotasks();
      expect(c.game.points, 0);
    });
  });

  test('roadworks begin with their sign and end with the end of all bans', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.roadworks));
      expect(c.reports.openRoadworks, isNotNull);
      see(900, sign(60));
      expect(c.limits.shownLimit, 60);
      see(1100, shape(SeenSign.roadworks));
      expect(c.reports.all, hasLength(1));
      see(1300, shape(SeenSign.allEnd));
      expect(c.reports.openRoadworks, isNull);
      expect(c.limits.own.sign == 60, isFalse);
      expect(c.mic.banner, startsWith('Kamera: Ende aller'));
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.reports.openRoadworks, isNotNull);
      expect(c.limits.shownLimit, 60);
    });
  });

  test('the end of a limit lifts it', () {
    drive((c, d, a, w, see) {
      see(700, sign(80));
      see(1000, shape(SeenSign.limitEnd));
      expect(c.limits.own.sign, anyOf(isNull, liftSign));
      expect(c.limits.shownLimit, isNull);
    });
  });

  test('a sticker on the lorry ahead is not put in', () {
    drive((c, d, a, w, see) {
      road = [sign(80)];
      d.to(1000);
      road = [];
      d.to(1100);
      expect(c.limits.shownLimit, isNull);
      expect(c.mic.banner, isNull);
    });
  });

  test('the same sign on both sides of the road goes in once', () {
    drive((c, d, a, w, see) {
      d.to(660);
      road = [shape(SeenSign.allEnd, x: 60), shape(SeenSign.allEnd, x: 700)];
      d.to(700);
      road = [];
      d.to(780);
      a.flushMicrotasks();
      expect(c.game.signs, hasLength(1));
      expect(c.tripInputs.entries.where((e) => e.kind == TripKind.sign), hasLength(1));
    });
  });

  test('aligned standing, nothing is put in', () {
    drive((c, d, a, w, see) {
      d.park();
      w.align(true);
      road = [sign(70)];
      a.elapse(const Duration(seconds: 3));
      road = [];
      a.elapse(const Duration(seconds: 3));
      expect(c.limits.shownLimit, isNull);
      expect(c.tripInputs.entries, isEmpty);
      w.align(false);
    });
  });

  test('every sign the camera knows has a name and an input', () {
    for (final s in SeenSign.values) {
      expect(seenName((kmh: null, sign: s)), isNotEmpty, reason: s.name);
      expect(commandsFor((kmh: null, sign: s), inRoadworks: false), isNotEmpty, reason: s.name);
    }
    expect(commandsFor((kmh: 70, sign: null), inRoadworks: false), [const SetLimit(70)]);
    final limits = signLimits.map((k) => seenName((kmh: k, sign: null)));
    expect(limits.first, 'Tempo 10');
  });
}
