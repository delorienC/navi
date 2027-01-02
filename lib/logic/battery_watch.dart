import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services/battery_service.dart';
import '../services/storage_service.dart';
import 'battery_use.dart';
import 'camera_watch.dart';
import 'navi_controller.dart';
import 'test_log.dart';

/// Measures the battery of the phone during every real drive and keeps the
/// last drives. No place is kept. While no drive is on it does nothing.
class BatteryWatch extends ChangeNotifier {
  /// The one of the app; the page reads it.
  static BatteryWatch instance = BatteryWatch(log: TestLog.instance);

  static const every = Duration(seconds: 30);
  static const maxDrives = 20;

  final BatteryService _battery;
  final StorageService _storage;
  final TestLog? _log;
  final DateTime Function() _now;

  NaviController? _c;
  AppLifecycleListener? _lifecycle;
  bool _hidden = false;
  DateTime? _taken;
  UseState _state = (view: UseView.map, mic: false, camera: false);
  Future<void> _work = Future.value();
  int _readings = 0;

  /// The drive that is on; null between drives.
  DriveUse? current;

  /// Finished drives, the newest first.
  List<DriveUse> drives = [];

  /// The phone tells nothing about its battery; null while unknown.
  bool? unknown;

  BatteryWatch({BatteryService? battery, StorageService? storage, this._log, DateTime Function()? now})
    : _battery = battery ?? BatteryService(),
      _storage = storage ?? StorageService(),
      _now = now ?? DateTime.now;

  /// All that was begun is measured and saved.
  Future<void> get settled => _work;

  void attach(NaviController c) {
    _c?.removeListener(_feed);
    _lifecycle?.dispose();
    current = null;
    _c = c..addListener(_feed);
    _lifecycle = AppLifecycleListener(onHide: () => _setHidden(true), onShow: () => _setHidden(false));
    _queue(() async {
      drives = await _storage.batteryDrives();
      unknown = await _battery.read() == null;
      notifyListeners();
    });
  }

  void _setHidden(bool hidden) {
    _hidden = hidden;
    _feed();
  }

  void _feed() {
    final c = _c;
    if (c == null || c.isDisposed) return;
    if ((c.navigating || c.free.active) && !c.simulating) {
      final state = (
        view: _hidden
            ? UseView.hidden
            : c.headUp
            ? UseView.headUp
            : UseView.map,
        mic: c.mic.on,
        camera: CameraWatch.instance.running,
      );
      if (current == null) return _begin(state);
      // The fixes of the GPS come every second: no timer of its own is needed.
      if (state == _state && _now().difference(_taken!).abs() < every) return;
      _take(); // up to now the old state held
      _state = state;
    } else {
      _end();
    }
  }

  void _begin(UseState state) {
    _state = state;
    _readings = 0;
    current = DriveUse(_now());
    _take();
  }

  void _end() {
    final drive = current;
    if (drive == null) return;
    _take();
    current = null;
    _queue(() async {
      if (drive.wholeSeconds >= UsePart.enough.inSeconds) drives = [drive, ...drives].take(maxDrives).toList();
      await _storage.setBatteryDrives(drives);
      notifyListeners();
    });
  }

  /// Reads the battery for the drive and the state of this moment.
  void _take() {
    final drive = current!, state = _state;
    _taken = _now();
    _queue(() async {
      final r = await _battery.read();
      unknown = r == null;
      if (r == null) return notifyListeners();
      drive.add(r, _now(), state);
      _log?.add('battery', {
        'percent': r.percent,
        'uah': ?r.chargeUah,
        'ua': ?r.currentUa,
        'mv': ?r.milliVolt,
        'celsius': ?r.celsius,
        'plugged': r.plugged,
        'view': state.view.name,
        'mic': state.mic,
        'camera': state.camera,
      });
      // Now and then, so that a drive is not lost if the app is closed in it.
      if (++_readings % 10 == 0 && drive.wholeSeconds >= UsePart.enough.inSeconds) {
        await _storage.setBatteryDrives([drive, ...drives].take(maxDrives).toList());
      }
      notifyListeners();
    });
  }

  /// Deletes the finished drives.
  Future<void> clear() {
    _queue(() async {
      drives = [];
      await _storage.setBatteryDrives(drives);
      notifyListeners();
    });
    return _work;
  }

  /// One after the other; a failure must not disturb the drive.
  void _queue(Future<void> Function() job) => _work = _work.then((_) => job()).catchError((Object _) {});

  @override
  void dispose() {
    _lifecycle?.dispose();
    _c?.removeListener(_feed);
    super.dispose();
  }
}
