import '../texts_camera.dart';
import 'navi_controller.dart';
import 'own_limit.dart';
import 'time_window.dart';
import 'road_report.dart';
import 'speed_watch.dart';
import 'trip_inputs.dart';
import 'way_ahead.dart';

/// Sets a speed limit or roadworks without any screen: used by the picker, by
/// the voice commands and by the tests. Every pick is counted for the order of
/// the values.
class LimitActions {
  final NaviController _c;
  LimitActions(this._c);

  /// The camera has read it, the driver has not said it.
  bool get seenNow => _c.tripInputs.heardNow == CameraTexts.heard;

  /// A limit ([liftSign] lifts). [toggle]: tapping the value in force switches
  /// it off, as a tap on the sign does; by voice it stays on. Returns false if
  /// nothing could be set.
  bool setLimit(int sign, {bool toggle = true, TimeWindow? window, bool seen = false}) {
    final own = _c.limits.own;
    if (!toggle && own.active && own.sign == sign && own.window == window) return true;
    _c.limitRanking.count(sign);
    _c.limits.tapSign(sign, window: window, seen: seen || seenNow);
    final me = _c.me;
    if (me != null && !_c.limits.repeats && _c.limits.own.active && _c.limits.own.sign == sign) {
      _c.tripInputs.add(TripKind.limit, _c.limits.ownStart ?? me, _c.heading, sign: sign);
    }
    return true;
  }

  /// Roadworks with a limit: a mark on the map where the driver is and the own
  /// limit. In running roadworks a new value changes their limit. The value in
  /// force stays on a second tap; roadworks end only with [endRoadworks].
  /// The mark does not depend on the own limit: it is made even if the limit
  /// cannot be set (limits not loaded, or not by car). [sign] is [liftSign] for
  /// roadworks without a limit.
  bool setRoadworks(int sign) {
    _c.limitRanking.count(sign);
    final own = _c.limits.own;
    if (!(own.active && own.sign == sign)) _c.limits.tapSign(sign, seen: seenNow);
    return _mark(sign == liftSign ? null : sign);
  }

  /// Roadworks without touching the own limit (by voice: "Baustelle").
  /// [meters]: how long they are, as their sign says.
  bool startRoadworks([int? meters]) {
    final ok = _mark(_c.reports.openRoadworks?.kmh);
    if (ok && meters != null) _c.reports.lasts(meters);
    return ok;
  }

  bool _mark(int? kmh) {
    final me = _c.me;
    if (_c.reports.openRoadworks != null) {
      _c.reports.setRoadworksLimit(kmh);
      return true;
    }
    if (me == null) return false;
    final known = _c.reports.knownWorks(me, _c.heading, repeatWithin(_c.speed));
    if (known != null) {
      _c.reports.reopen(known, kmh); // confirmed: the mark stays where it was
      return true;
    }
    final made = _c.reports.add(ReportKind.roadworks, me, kmh: kmh, bearing: _c.heading);
    _c.tripInputs.add(TripKind.works, me, _c.heading, ref: made.id);
    return true;
  }

  /// The roadworks end here: their limit ends, the stretch stays on the map.
  /// Returns false if no roadworks are running.
  bool endRoadworks() {
    final me = _c.me;
    if (me == null || _c.reports.openRoadworks == null) return false;
    _c.reports.endRoadworks(me, kmh: _c.reporter.works.limit);
    _c.limits.release();
    return true;
  }
}
