import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/test_log_store.dart';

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
  late List<RingLook> road;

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
      final w = CameraWatch(
        camera,
        log: log,
        read: (_) async => (pictures = (pictures ?? 1000000) - 1) < 0 ? [] : road,
        now: () => a.getClock(DateTime(2026)).now(),
      )..attach(c);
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

  test('a read limit shows for four seconds, is written down and never becomes the limit', () {
    drive((c, d, a, w) {
      w.use(true);
      c.limits.tapSign(50);
      d.to(600);
      road = [sign(80)];
      d.to(660);
      expect(w.note, (kmh: 80, behind: null));
      road = [];
      d.to(700);
      expect(w.note?.kmh, 80);
      d.to(800);
      expect(w.note, isNull);
      expect(c.limits.shownLimit, 50);
      road = [sign(80)];
      d.to(860);
      expect(w.note?.kmh, isNull, reason: 'the same value within 30 seconds');
      road = [];
      d.to(1500);
      road = [sign(80)];
      d.to(1560);
      expect(w.note?.kmh, 80);
      a.flushMicrotasks();
      final noted = lines.of('camera_limit').toList();
      expect(noted, hasLength(2));
      expect(noted.first, allOf(containsPair('seen', 80), containsPair('known', 50), containsPair('px', 50)));
    });
  });

  test('a sign that is hard to read is noticed first and told when the car is past it', () {
    drive((c, d, a, w) {
      w.use(true);
      d.to(600);
      road = [sign(80, sure: .76)];
      pictures = 2;
      d.to(605);
      expect(w.note, (kmh: null, behind: null));
      d.to(645);
      expect(w.note?.kmh, 80);
      expect(w.note?.behind, inInclusiveRange(20, 60));
      a.flushMicrotasks();
      expect(lines.of('camera_limit').single['late'], greaterThan(800));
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
      expect(camera.startedWith, isNull);
      bool? sharp;
      w.focusAt(const Offset(.4, .7)).then((s) => sharp = s);
      a.elapse(const Duration(seconds: 1));
      expect((sharp, w.focusChosen, camera.taps.single), (true, true, (.4, .7)));
      w.align(false);
      a.elapse(const Duration(seconds: 1));

      final later = CameraWatch(camera, read: (_) async => road)..attach(c);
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
      w.focusBySelf();
      a.elapse(const Duration(seconds: 1));
      expect((w.focusChosen, camera.bySelf), (false, 1));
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
      expect(w.note?.kmh, 30, reason: 'as long as the sign is in view');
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
}
