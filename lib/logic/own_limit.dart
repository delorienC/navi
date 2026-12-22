import '../services/speed_limit.dart';
import 'time_window.dart';

/// Sign value for "Aufhebung": all limits on the stretch are lifted.
const int liftSign = 0;

/// A limit the driver set by tapping a sign. The driver's word always counts
/// more than the map: no value from OpenStreetMap or its road class changes,
/// covers or ends it. It ends by the driver ("Ende", a new sign), at a turn or
/// an exit, at a town border or at the end of the navigation.
///
/// The one thing the map may do: a lifted limit ("Ende", no number) gives way
/// when the map delivers a new value of its own, see [liftOver].
///
/// A limit with a [window] (hours) is set at any time but holds only inside
/// the window; outside it what held before goes on (an earlier own limit,
/// else the map). The time decides by itself while driving.
class OwnLimit {
  final DateTime Function() _now;
  int? _sign;
  SpeedLimit _limit = SpeedLimit.unknown;
  SpeedLimit _osmSeen = SpeedLimit.unknown;
  TimeWindow? _window;

  /// What held before a timed limit was set on top of it.
  ({int sign, SpeedLimit limit})? _below;

  /// The limit without hours that this one replaced.
  ({int sign, SpeedLimit limit})? _previous;

  OwnLimit([DateTime Function()? now]) : _now = now ?? DateTime.now;

  /// The hours of the limit set, null if it holds at all times.
  TimeWindow? get window => _window;

  /// True if the limit set holds now (always without hours).
  bool get holds => _sign != null && (_window?.contains(_now()) ?? true);

  /// The tapped sign ([liftSign] for lifting), null if none is set.
  int? get sign => _sign;

  /// The limit to apply instead of the OpenStreetMap value, null if none is
  /// set or the hours of the one set are not now.
  SpeedLimit? get limit {
    if (_sign == null) return null;
    return holds ? _limit : _below?.limit;
  }

  /// The value the driver set, also outside its hours.
  SpeedLimit? get setLimit => _sign == null ? null : _limit;

  bool get active => _sign != null;

  /// A tap on a sign. [osm] is the limit read from OpenStreetMap right now.
  /// Tapping the active sign switches the own limit off.
  bool tap(int sign, SpeedLimit osm, {TimeWindow? window}) {
    if (sign == _sign && window == _window) {
      clear();
      return true;
    }
    _previous = _sign != null && _window == null && _sign != liftSign ? (sign: _sign!, limit: _limit) : null;
    _below = window != null ? _previous : null;
    _window = window;
    _sign = sign;
    _limit = sign == liftSign ? SpeedLimit.none : SpeedLimit.kmh(sign); // lifting shows no number
    _osmSeen = _known(osm);
    return true;
  }

  /// Looks at the current OpenStreetMap value (call it with every position
  /// fix). Returns true only for a lifted limit when the map shows a value
  /// that differs from the one seen when it was lifted: the lifting is over.
  /// A limit with a number is never touched.
  bool liftOver(SpeedLimit osm) {
    if (_sign != liftSign) return false;
    final seen = _known(osm);
    if (seen.kind == SpeedLimitKind.unknown || seen == _osmSeen) return false;
    final first = _osmSeen.kind == SpeedLimitKind.unknown;
    _osmSeen = seen;
    return !first;
  }

  /// Sets a stored value back; the OpenStreetMap value is read afresh.
  void restore(int sign, SpeedLimit limit, {TimeWindow? window}) {
    _previous = null;
    _below = null;
    _window = window;
    _sign = sign;
    _limit = limit;
    _osmSeen = SpeedLimit.unknown;
  }

  /// Gives the limit set the hours [w] afterwards ("Uhrzeit 6 bis 22" after
  /// "Tempo 80"). The earlier limit it replaced holds outside them.
  bool setWindow(TimeWindow w) {
    if (_sign == null || _sign == liftSign) return false;
    _window = w;
    _below = _previous;
    return true;
  }

  void clear() {
    _previous = null;
    _below = null;
    _window = null;
    _sign = null;
    _limit = SpeedLimit.unknown;
    _osmSeen = SpeedLimit.unknown;
  }

  /// A value that is not shown (conditional) counts as not read.
  SpeedLimit _known(SpeedLimit osm) => osm.showable ? osm : SpeedLimit.unknown;
}
