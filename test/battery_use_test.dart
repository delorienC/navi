import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/battery_use.dart';
import 'package:navi/logic/battery_watch.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/battery_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const UseState _map = (view: UseView.map, mic: false, camera: false);
final _start = DateTime(2026, 12, 29, 10);
DateTime _at(int minutes) => _start.add(Duration(minutes: minutes));

/// A full battery of 5000 mAh that loses 10 mAh a minute: 12 percent an hour.
class _Draining extends BatteryService {
  final DateTime Function() now;
  bool plugged = false, silent = false;
  int asked = 0;
  _Draining(this.now);

  @override
  Future<BatteryReading?> read() async {
    asked++;
    final left = 4000000 - now().difference(_start).inSeconds * 10000 ~/ 60;
    return silent ? null : BatteryReading(percent: (left / 50000).round(), chargeUah: left, plugged: plugged);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('one drive', () {
    test('the charge counter gives parts of a percent', () {
      final d = DriveUse(_start)
        ..add(const BatteryReading(percent: 80, chargeUah: 4000000), _start, _map)
        ..add(const BatteryReading(percent: 80, chargeUah: 3980000), _at(6), _map);
      expect(d.total.percent, closeTo(0.4, 0.001));
      expect(d.total.perHour, closeTo(4, 0.01));
    });

    test('without a counter whole percent are taken', () {
      final d = DriveUse(_start)
        ..add(const BatteryReading(percent: 80), _start, _map)
        ..add(const BatteryReading(percent: 77), _at(30), _map);
      expect(d.total.perHour, closeTo(6, 0.001));
    });

    test('a counter that cannot be true is not used', () {
      final d = DriveUse(_start)
        ..add(const BatteryReading(percent: 100, chargeUah: 10000), _start, _map)
        ..add(const BatteryReading(percent: 97, chargeUah: 10000), _at(30), _map);
      expect(d.total.percent, 3);
    });

    test('time on a cable is not measured, also where it begins or ends', () {
      final d = DriveUse(_start)
        ..add(const BatteryReading(percent: 80), _start, _map)
        ..add(const BatteryReading(percent: 79), _at(10), _map)
        ..add(const BatteryReading(percent: 79, plugged: true), _at(12), _map)
        ..add(const BatteryReading(percent: 90, plugged: true), _at(30), _map)
        ..add(const BatteryReading(percent: 91), _at(31), _map)
        ..add(const BatteryReading(percent: 90), _at(41), _map);
      expect(d.pluggedSeconds, 21 * 60);
      expect(d.total.seconds, 20 * 60);
      expect(d.total.percent, 2);
    });

    test('nothing is said below five minutes', () {
      expect(const UsePart(299, 1).perHour, isNull);
      expect(const UsePart(300, 1).perHour, 12);
    });

    test('it is the same after saving; states of several drives are put together', () async {
      const other = (view: UseView.headUp, mic: true, camera: false);
      final d = DriveUse(
        _start,
        parts: {_map: const UsePart(600, 2), other: const UsePart(300, 3)},
        pluggedSeconds: 60,
      );
      await StorageService().setBatteryDrives([d]);
      final again = (await StorageService().batteryDrives()).single;
      expect(again.toJson(), d.toJson());
      final head = useWhere([d, again], (s) => s.view == UseView.headUp);
      expect((head.seconds, head.percent), (600, 6));
    });
  });

  test('answers of the phone without sense are not taken', () {
    expect(BatteryReading.parse(null), isNull);
    expect(BatteryReading.parse({'percent': -2147483648}), isNull);
    final r = BatteryReading.parse({
      'percent': 50,
      'chargeUah': -2147483648,
      'currentUa': 0,
      'tenthsCelsius': 312,
      'plugged': true,
    })!;
    expect((r.chargeUah, r.currentUa, r.celsius, r.plugged), (null, null, 31.2, true));
  });

  test('the phone is asked over the channel; no answer is no reading', () async {
    const channel = MethodChannel('navi/battery');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    expect(await BatteryService().read(), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async => {'percent': 64, 'chargeUah': 3200000});
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect((await BatteryService().read())!.chargeUah, 3200000);
  });

  group('while driving', () {
    /// Runs [body] with a watch on a controller in a time of its own.
    void run(void Function(FakeAsync time, NaviController c, BatteryWatch w, _Draining battery) body) =>
        fakeAsync((time) {
          final clock = time.getClock(_start);
          final battery = _Draining(clock.now);
          final w = BatteryWatch(battery: battery, now: clock.now);
          final c = NaviController(
            location: TestLocation(),
            storage: StorageService(),
            voice: TestVoice(),
            speech: FakeSpeech(),
            keepAwake: TestKeepAwake(),
            now: clock.now,
          );
          w.attach(c);
          time.flushMicrotasks();
          body(time, c, w, battery);
          c.dispose();
          w.dispose();
          time.flushMicrotasks();
        });

    /// So many seconds northwards at 50 km/h.
    void drive(FakeAsync time, NaviController c, int seconds) {
      for (var i = 0; i < seconds; i++) {
        time.elapse(const Duration(seconds: 1));
        final at = 50 + (c.me == null ? 0.0 : c.me!.latitude - 50 + 0.000126);
        c.applyPosition(LatLng(at, 10), speed: 14, heading: 0);
      }
    }

    test(
      'a drive is measured from its start to its end and kept',
      () => run((time, c, w, battery) {
        time.elapse(const Duration(minutes: 5));
        expect(battery.asked, 1, reason: 'nothing is asked while no drive is on');
        drive(time, c, 660);
        expect(c.free.active, isTrue);
        expect(w.current!.total.perHour, closeTo(12, 0.5));
        c.free.end();
        time.flushMicrotasks();
        expect(w.current, isNull);
        expect(w.drives.single.total.perHour, closeTo(12, 0.5));
        final before = battery.asked;
        time.elapse(const Duration(minutes: 5));
        expect(battery.asked, before);
        List<DriveUse>? kept;
        StorageService().batteryDrives().then((v) => kept = v);
        time.flushMicrotasks();
        expect(kept, hasLength(1));
        w.clear();
        time.flushMicrotasks();
        expect(w.drives, isEmpty);
      }),
    );

    test(
      'head-up view, microphone and background are counted on their own',
      () => run((time, c, w, battery) {
        drive(time, c, 330);
        c.prefs.headUp = true;
        drive(time, c, 330);
        c.prefs.headUp = false;
        c.mic.enable(announce: false);
        time.flushMicrotasks();
        drive(time, c, 330);
        c.mic.disable(announce: false);
        time.flushMicrotasks();
        final binding = TestWidgetsFlutterBinding.instance;
        for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
          binding.handleAppLifecycleStateChanged(s);
        }
        drive(time, c, 330);
        for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          binding.handleAppLifecycleStateChanged(s);
        }
        time.flushMicrotasks();
        final parts = w.current!.parts;
        for (final s in <UseState>[
          _map,
          (view: UseView.headUp, mic: false, camera: false),
          (view: UseView.map, mic: true, camera: false),
          (view: UseView.hidden, mic: false, camera: false),
        ]) {
          expect(parts[s]?.seconds, closeTo(330, 15), reason: '$s');
        }
      }),
    );

    test(
      'a short drive is not kept',
      () => run((time, c, w, battery) {
        drive(time, c, 120);
        c.free.end();
        time.flushMicrotasks();
        expect(w.drives, isEmpty);
      }),
    );

    test(
      'a phone that tells nothing is noticed',
      () => run((time, c, w, battery) {
        battery.silent = true;
        drive(time, c, 60);
        expect(w.unknown, isTrue);
      }),
    );
  });
}
