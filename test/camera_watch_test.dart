import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_sight.dart';
import 'package:navi/logic/camera_tuning.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/logic/trip_entry.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/sign_arch.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/test_log_store.dart';
import 'package:navi/texts_camera.dart';

import 'support/fake_camera.dart';
import 'support/north_drive.dart';
import 'support/sign_looks.dart';

class _Lines implements TestLogStore {
  final text = StringBuffer();
  @override
  Future<void> append(String file, String text) async => this.text.write(text);
  @override
  Future<List<String>> files() async => const [];
  @override
  Future<void> delete(String file) async {}
  Iterable<Map<String, dynamic>> of(String event) => const LineSplitter()
      .convert('$text')
      .map((l) => jsonDecode(l) as Map<String, dynamic>)
      .where((l) => l['e'] == event);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeCamera camera;
  late List<SignLook> road;

  /// In how many pictures more [road] is seen; null: in all.
  int? pictures;
  late _Lines lines;

  void drive(void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch w) body) {
    camera = FakeCamera();
    road = [];
    pictures = null;
    lines = _Lines();
    northDrive((c, d, a) {
      final log = TestLog(lines)..setOn(true);
      a.flushMicrotasks();
      camera.road = () => (pictures = (pictures ?? 1000000) - 1) < 0 ? [] : road;
      final w = CameraWatch(camera, log: log, now: () => a.getClock(DateTime(2026)).now())..attach(c);
      body(c, d, a, w);
      w.dispose();
      a.flushMicrotasks();
      expect(camera.running, isFalse);
    });
  }

  test('off at first: the camera is never touched', () {
    expect(const MapViewSettings().cameraTest, isFalse);
    expect(MapViewSettings.decode('{}').cameraTest, isFalse);
    expect(MapViewSettings.decode(const MapViewSettings(cameraTest: true).encode()).cameraTest, isTrue);
    drive((c, d, a, w) {
      d.to(1000);
      expect((camera.starts, camera.frames), (0, 0));
    });
  });

  test('it runs only on a drive and only looks while the car moves', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(1000);
      expect(camera.running && w.running, isTrue);
      final before = camera.frames;
      expect(before, greaterThan(30), reason: 'several pictures a second at 72 km/h');
      d.park();
      a.elapse(const Duration(seconds: 20));
      expect(camera.frames, before);
      expect(c.free.active, isFalse);
      expect(camera.running || w.running, isFalse, reason: 'the drive is over');
    });
  });

  test('a slow phone rests after each picture, a quick one keeps its pace', () {
    int pictures(int millis) {
      late int frames;
      drive((c, d, a, w) {
        camera.takes = Duration(milliseconds: millis);
        w.use(true);
        d.to(600);
        final before = camera.frames;
        d.to(1000); // 20 seconds
        frames = camera.frames - before;
        w.use(false);
        a.elapse(const Duration(seconds: 2));
      });
      return frames;
    }

    expect(pictures(400), closeTo(20000 / 600, 2), reason: '400 ms of work, 200 ms of rest');
    expect(pictures(50), closeTo(20000 / 125, 5));
  });

  test('it tells when the car stops and drives on, not at every place', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(600);
      final told = <bool>[];
      void listen() => told.add(w.standing);
      w.addListener(listen);
      d.to(700);
      expect(told, isEmpty);
      c.applyPosition(NorthDrive.at(700), speed: 0, accuracy: 5, heading: 0, time: d.now);
      expect(told, [true]);
      d.to(720);
      expect(told, [true, false]);
      w.removeListener(listen);
    });
  });

  test('the end of the drive tells what the camera had to do', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(600);
      road = [sign(80), other()];
      d.to(660);
      road = [];
      d.to(700);
      w.use(false);
      a.flushMicrotasks();
      final off = lines.of('camera').last;
      expect(off, allOf(containsPair('state', 'off'), containsPair('signs', 1)));
      expect(off['maybe'], greaterThan(4));
      expect(off['rings'], 2 * (off['maybe'] as int));
    });
  });

  test('what was made sharp is kept for the next drives, until the camera shall do it by itself', () {
    drive((c, d, a, w) {
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      expect(camera.startedWith, CameraTuning.far, reason: 'sharp in the distance');
      bool? sharp;
      w.focusAt(const Offset(.4, .7)).then((s) => sharp = s);
      a.elapse(const Duration(seconds: 1));
      expect((sharp, w.focusChosen, camera.taps.single), (true, true, (.4, .7)));
      w.align(false);
      a.elapse(const Duration(seconds: 1));

      final later = CameraWatch(camera)..attach(c);
      later.use(true);
      d.restart();
      d.to(800);
      expect(camera.startedWith, .2);
      later.dispose();

      d.park();
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      camera.distance = null;
      w.focusAt(const Offset(.5, .5)).then((s) => sharp = s);
      a.elapse(const Duration(seconds: 1));
      expect((sharp, w.focusChosen), (false, false));
      camera.distance = .3;
      w.focusAt(const Offset(.5, .5));
      a.elapse(const Duration(seconds: 1));
      w.aimBySelf();
      a.elapse(const Duration(seconds: 1));
      expect((w.focusChosen, camera.tuned.last.focus), (false, CameraTuning.far));
    });
  });

  test('the end of the road is kept for the way the phone is held, and moves the arch', () {
    drive((c, d, a, w) {
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      expect((w.aimChosen, camera.ends.last), (false, Offset.zero));
      expect(w.aimAt(const Offset(.6, .8)), isNull);
      a.elapse(const Duration(seconds: 1));
      final end = camera.ends.last;
      expect((w.aimChosen, w.focusChosen), (true, false));
      expect(end.dx, closeTo(.1, .001));
      expect(w.aimAt(const Offset(.99, .8)), RoadOff.right);
      expect(w.aimAt(const Offset(.6, .8)), isNull);
      w.keepAim();
      w.align(false);
      a.elapse(const Duration(seconds: 1));

      camera.ends.clear();
      final later = CameraWatch(camera)..attach(c);
      later.use(true);
      d.restart();
      d.to(800);
      expect((camera.ends.last - end).distance, lessThan(.001));
      camera.turned = 90;
      d.to(900);
      expect(camera.ends.last, Offset.zero, reason: 'held otherwise: the middle');
      camera.turned = 0;
      later.dispose();

      d.park();
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      w.aimBySelf();
      a.elapse(const Duration(seconds: 1));
      expect((w.aimChosen, camera.ends.last), (false, Offset.zero));
    });
  });

  test('a lens that is still searching does not undo a newer choice', () {
    drive((c, d, a, w) {
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      camera.searches = const Duration(seconds: 2);
      w.focusAt(const Offset(.4, .7));
      a.elapse(const Duration(seconds: 1));
      w.aimBySelf();
      a.elapse(const Duration(seconds: 3));
      expect((w.focusChosen, camera.tuned.last.focus), (false, CameraTuning.far));

      camera.distance = null;
      w.focusAt(const Offset(.4, .7));
      a.elapse(const Duration(seconds: 1));
      camera.distance = .3;
      w.focusAt(const Offset(.5, .7));
      camera.tuned.clear();
      a.elapse(const Duration(milliseconds: 1500));
      expect(camera.tuned.where((t) => t.focus == CameraTuning.far), isEmpty, reason: 'it searches for the second tap');
      a.elapse(const Duration(seconds: 2));
      expect((w.focusChosen, camera.tuned.last.focus), (true, .3));
    });
  });

  test('leaving the page while the lens still searches keeps the distance chosen before', () {
    drive((c, d, a, w) {
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      w.focusAt(const Offset(.4, .7));
      a.elapse(const Duration(seconds: 1));
      expect(w.focusChosen, isTrue);
      camera.distance = null; // a closed camera gives no distance
      w.focusAt(const Offset(.5, .5));
      w.align(false);
      a.elapse(const Duration(seconds: 1));
      expect(w.focusChosen, isTrue);
    });
  });

  test('in the background no picture is asked for, also with the page open', () {
    drive((c, d, a, w) {
      final binding = TestWidgetsFlutterBinding.instance;
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 1));
      expect(camera.asks, greaterThan(5));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      a.elapse(const Duration(milliseconds: 300));
      final before = camera.asks;
      a.elapse(const Duration(seconds: 10));
      expect(camera.asks, before);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      a.elapse(const Duration(seconds: 1));
      expect(camera.asks, greaterThan(before), reason: 'back on the screen');
    });
  });

  test('without the permission it says so on this drive, and tries again on the next', () {
    drive((c, d, a, w) {
      camera.answer = CameraStart.denied;
      w.use(true);
      d.to(1000);
      expect((camera.starts, camera.asked), (1, 0), reason: 'no question on the road');
      expect(w.shownTrouble, CameraTrouble.denied);
      w.dismissTrouble();
      expect(w.shownTrouble, isNull);
      d.park();
      camera.answer = CameraStart.on;
      d.restart();
      d.to(800);
      expect(w.running, isTrue);
      expect(w.shownTrouble, isNull);
    });
  });

  test('a camera that gives no pictures is given back and named', () {
    drive((c, d, a, w) {
      camera.none = true;
      w.use(true);
      d.to(1200);
      expect(w.shownTrouble, CameraTrouble.failed);
      expect(camera.running, isFalse);
    });
  });

  test('the switch asks for the camera at once, standing, and gives it back', () {
    drive((c, d, a, w) {
      d.park();
      w.switchTo(true);
      a.flushMicrotasks();
      expect((camera.asked, camera.running), (1, false));
      camera.answer = CameraStart.denied;
      w.switchTo(false);
      w.switchTo(true);
      a.flushMicrotasks();
      expect(w.trouble, CameraTrouble.denied);
    });
  });

  test('dark pictures are told, on the drive and in the log, and the next ones taken otherwise', () {
    drive((c, d, a, w) {
      camera
        ..light = 5
        ..nanos = 33000000
        ..iso = 1600;
      w.use(true);
      d.to(700);
      expect((w.state, w.poor), (CameraState.poor, PoorSight.dark));
      expect(camera.tuned, isNotEmpty);
      expect(camera.tuned.every((t) => t.nanos! <= CameraTuning.inTheDark), isTrue);
      expect(camera.tuned.last.focus, CameraTuning.far);
      w.use(false);
      a.flushMicrotasks();
      final off = lines.of('camera').last;
      expect(off, allOf(containsPair('light', 5), containsPair('size', '320x180'), containsPair('ms', 60)));
      expect(off['dark'], off['pictures']);
    });
  });

  test('a limit that cannot be read is told', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(600);
      road = [sign(80, sure: .3)];
      d.to(640);
      expect(w.state, CameraState.reading);
      road = [];
      d.to(680);
      expect(w.state, CameraState.unread);
      expect(c.limits.shownLimit, isNull);
      d.to(800);
      expect(w.state, CameraState.runs);
    });
  });

  test('to align it, the camera gives pictures while the car stands', () {
    drive((c, d, a, w) {
      d.park();
      w.use(true);
      w.align(true);
      a.elapse(const Duration(seconds: 2));
      expect(w.preview.value, isNotNull);
      expect(w.marks.value, isEmpty);
      road = [sign(30, x: 160, y: 90, px: 32), other()];
      a.elapse(const Duration(seconds: 1));
      final mark = w.marks.value.single.at;
      expect(mark.left, closeTo(144 / 320, .001));
      expect(mark.bottom, closeTo(106 / 180, .001));
      a.elapse(const Duration(seconds: 9));
      expect(w.note?.what?.kmh, 30, reason: 'as long as the sign is in view');
      road = [];
      a.elapse(const Duration(milliseconds: 700));
      expect(w.marks.value, hasLength(1), reason: 'it does not flicker');
      a.elapse(const Duration(seconds: 2));
      expect(w.marks.value, isEmpty);
      w.align(false);
      a.flushMicrotasks();
      expect(camera.running, isFalse);
      expect(w.preview.value, isNull);
    });
  });

  test('a phone that has become slow at reading: the camera starts anew, later with a word', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(600);
      expect(camera.starts, 1);
      camera.ms = 900;
      d.to(1000);
      expect((camera.starts, camera.running), (2, true));
      expect(c.mic.banner, isNull);
      final before = camera.frames;
      d.to(1200);
      expect(camera.frames, greaterThan(before), reason: 'it goes on looking');
      final told = <String?>{};
      while (camera.starts < 3 || told.length < 2) {
        d.to(d.driven + 20);
        told.add(c.mic.banner);
      }
      expect(told, contains(CameraTexts.slow));
      expect([for (final l in lines.of('camera_slow')) l['ms']], everyElement(greaterThan(350)));
    });
  });

  test('with a sign in view the phone does not rest', () {
    int between(bool seen) {
      late int frames;
      drive((c, d, a, w) {
        camera.takes = const Duration(milliseconds: 200);
        w.use(true);
        d.to(1000);
        if (seen) road = [sign(50, sure: .6)];
        final before = camera.frames;
        d.to(1400);
        frames = camera.frames - before;
      });
      return frames;
    }

    expect(between(true), greaterThan(between(false) * 1.3));
  });

  group('a limit that went by after a glimpse', () {
    void glimpse(void Function(NaviController c, NorthDrive d, FakeAsync a) then) => drive((c, d, a, w) {
      w.use(true);
      d.to(400);
      road = [sign(30, sure: .9)];
      pictures = 1;
      d.to(460);
      then(c, d, a);
    });

    test('is asked about and not put in; "Ja" puts it in', () {
      glimpse((c, d, a) {
        expect(c.mic.banner, CameraTexts.glimpsed('Tempo 30'));
        expect(c.limits.shownLimit, isNot(30));
        c.mic.acceptSeen();
        d.to(500);
        expect(c.limits.shownLimit, 30);
      });
    });

    test('a 50 before it that the car is not beside yet goes in first, then it is asked about', () {
      drive((c, d, a, w) {
        w.use(true);
        d.to(400);
        road = [sign(50, px: 30)];
        pictures = 3;
        d.to(420);
        road = [sign(30, sure: .9, px: 28)];
        pictures = 1;
        while (c.limits.shownLimit != 50) {
          expect(c.mic.banner, isNull, reason: 'not before the 50, at ${d.driven} m');
          d.to(d.driven + 2);
        }
        expect(c.mic.banner, CameraTexts.glimpsed('Tempo 30'));
        c.mic.acceptSeen();
        d.to(600);
        expect(c.limits.shownLimit, 30);
      });
    });

    test('"Nein": nobody asks again after the drive', () {
      glimpse((c, d, a) {
        c.mic.refuseSeen();
        expect(c.mic.banner, 'Nicht eingetragen');
        d.to(1200);
        expect(c.tripInputs.entries, isEmpty);
      });
    });

    test('no answer: the question comes after the drive', () {
      glimpse((c, d, a) {
        d.to(1200);
        expect(c.tripInputs.entries.single.kind, TripKind.asked);
        expect(c.limits.shownLimit, isNot(30));
      });
    });
  });
}
