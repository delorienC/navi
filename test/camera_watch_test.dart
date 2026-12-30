import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_votes.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/test_log.dart';
import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/test_log_store.dart';

import 'support/fake_camera.dart';
import 'support/north_drive.dart';

SeenLimit _sign(int kmh, {double score = 0.7, int px = 50}) => (kmh: kmh, score: score, diameter: px);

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

  group('votes', () {
    test('a limit counts when two of three pictures show it', () {
      final v = CameraVotes();
      expect(v.add([_sign(60)], speed: 10), isEmpty);
      expect(v.add([], speed: 10), isEmpty);
      expect(v.add([_sign(60)], speed: 10).single.kmh, 60);
      v.clear();
      v.add([_sign(60)], speed: 10);
      v.add([], speed: 10);
      v.add([], speed: 10);
      expect(v.add([_sign(60)], speed: 10), isEmpty, reason: 'too long ago');
      expect(v.add([_sign(80)], speed: 10), isEmpty, reason: 'another value');
    });

    test('fast, one clear and large picture is enough, a poor one is not', () {
      expect(CameraVotes().add([_sign(100, score: 0.9)], speed: 30), hasLength(1));
      expect(CameraVotes().add([_sign(100, score: 0.9)], speed: 15), isEmpty);
      expect(CameraVotes().add([_sign(100, score: 0.7)], speed: 30), isEmpty);
      expect(CameraVotes().add([_sign(100, score: 0.9, px: 30)], speed: 30), isEmpty);
    });
  });

  late FakeCamera camera;
  late List<SeenLimit> road;
  late _Lines lines;

  void drive(void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch w) body) {
    camera = FakeCamera();
    road = [];
    lines = _Lines();
    northDrive((c, d, a) {
      final log = TestLog(lines)..setOn(true);
      a.flushMicrotasks();
      final w = CameraWatch(camera, log: log, read: (_) async => road, now: () => a.getClock(DateTime(2026)).now())
        ..attach(c);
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
      expect(before, greaterThan(30), reason: 'three pictures a second at 72 km/h');
      d.park();
      a.elapse(const Duration(seconds: 20));
      expect(camera.frames, before);
      expect(c.free.active, isFalse);
      expect(camera.running || w.running, isFalse, reason: 'the drive is over');
    });
  });

  test('a seen limit shows for four seconds, is written down and never becomes the limit', () {
    drive((c, d, a, w) {
      w.use(true);
      c.limits.tapSign(50);
      d.to(600);
      road = [_sign(80)];
      d.to(620);
      expect(w.seen, 80);
      road = [];
      d.to(680);
      expect(w.seen, 80);
      d.to(740);
      expect(w.seen, isNull);
      expect(c.limits.shownLimit, 50);
      road = [_sign(80)];
      d.to(800);
      expect(w.seen, isNull, reason: 'the same value within 30 seconds');
      road = [];
      d.to(1200);
      road = [_sign(80)];
      d.to(1240);
      expect(w.seen, 80);
      a.flushMicrotasks();
      final noted = lines.of('camera_limit').toList();
      expect(noted, hasLength(2));
      expect(noted.first, allOf(containsPair('seen', 80), containsPair('known', 50), containsPair('px', 50)));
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
      w.align(false);
      a.flushMicrotasks();
      expect(camera.running, isFalse);
      expect(w.preview.value, isNull);
    });
  });
}
