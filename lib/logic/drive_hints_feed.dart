import '../models.dart';
import 'drive_hints.dart';
import 'navi_controller.dart';
import 'pressure_watch.dart';

/// The motion sensors run only while a car is navigated; they get the speed
/// and the position, whose course shows curves also without a gyroscope.
void feedDriveHints(NaviController c, DriveHints hints) {
  final car = c.navigating && c.engine?.route.mode == TravelMode.car;
  if (car) {
    hints.start();
    hints.speed(c.speed);
    final me = c.me;
    if (me != null) hints.position(me);
  } else if (hints.running) {
    hints.stop();
  }
}

/// The barometer runs while any route is navigated; the air pressure shows
/// in the speedometer.
void feedPressure(NaviController c, PressureWatch pressure) {
  if (c.navigating) {
    pressure.start();
  } else if (pressure.running) {
    pressure.stop();
  }
}
