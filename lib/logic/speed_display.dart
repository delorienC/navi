import '../services/speed_limit.dart';
import 'speed_watch.dart';
import 'time_window.dart';

/// Is the own speed above the limit? A margin of 3 km/h switches it on and
/// only 1 km/h above the limit switches it off again, so it does not flicker.
bool isOverLimit({required double kmh, required int limit, required bool wasOver}) =>
    wasOver ? kmh > limit + 1 : kmh > limit + 3;

/// What the display shows of the limit in force.
extension SpeedDisplay on SpeedWatch {
  /// Limit in km/h to show, null shows nothing (unknown, none, conditional).
  int? get shownLimit => limit.kind == SpeedLimitKind.value && limit.showable ? limit.kmh : null;

  /// The hours of the own limit while it holds, else null.
  TimeWindow? get shownWindow => own.holds ? own.window : null;
}
