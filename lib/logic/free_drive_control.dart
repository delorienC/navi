import 'package:latlong2/latlong.dart';

import 'free_drive.dart';
import 'speed_watch.dart';

/// Runs the free drive: tells the limits when to start and stop looking at
/// the road without a route, and feeds them every fix.
class FreeDriveControl {
  final FreeDrive _drive = FreeDrive();
  final SpeedWatch _limits;
  final DateTime Function() _now;
  final void Function() _changed;

  /// Keeps the screen on while the free drive lasts.
  final void Function(bool) _awake;

  /// The driver ended the free drive with the button.
  final void Function() _ended;

  /// The free drive ended by itself after a long stop.
  final void Function()? _stood;

  FreeDriveControl(this._limits, this._now, this._changed, this._awake, this._ended, [this._stood]);

  /// Driving by car without a destination.
  bool get active => _drive.active;

  /// One fix while no navigation runs. [car]: the travel mode is the car.
  void feed(LatLng pos, double? heading, double speedMs, {required bool car, DateTime? time}) {
    final change = _drive.update(speedMs: speedMs, now: time ?? _now(), car: car, navigating: false);
    if (change == true) {
      _limits.startFree();
    } else if (change == false) {
      _limits.stop();
    }
    if (change != null) {
      _awake(change);
      if (!change) _stood?.call();
      _changed();
    }
    if (_drive.active) _limits.update(pos, heading, speedMs);
  }

  /// The end button: ends at once, without asking.
  void end() {
    if (!_drive.active) return;
    _drive.end();
    _limits.stop();
    _awake(false);
    _ended();
    _changed();
  }

  /// After a search for a place to park: as before it.
  void resume(bool on) {
    if (on) {
      _drive.resume();
      _limits.startFree();
    }
    _awake(on);
  }

  /// A navigation begins: it takes over from the free drive.
  void navigationStarted() => _drive.update(speedMs: 0, now: _now(), car: true, navigating: true);

  /// A navigation ended: a car that goes on is in free drive at once.
  void navigationEnded() => _drive.afterNavigation();
}
