import '../services/speed_limit.dart';

/// Sign value for "Aufhebung": all limits on the stretch are lifted.
const int liftSign = 0;

/// A limit the driver set by tapping a sign. The driver's word always counts
/// more than the map: no value from OpenStreetMap or its road class changes,
/// covers or ends it. It ends by the driver ("Ende", a new sign), at a turn or
/// an exit, at a town border or at the end of the navigation.
///
/// The one thing the map may do: a lifted limit ("Ende", no number) gives way
/// when the map delivers a new value of its own, see [liftOver].
class OwnLimit {
  int? _sign;
  SpeedLimit _limit = SpeedLimit.unknown;
  SpeedLimit _osmSeen = SpeedLimit.unknown;

  /// The tapped sign ([liftSign] for lifting), null if none is set.
  int? get sign => _sign;

  /// The limit to apply instead of the OpenStreetMap value, null if none is set.
  SpeedLimit? get limit => _sign == null ? null : _limit;

  bool get active => _sign != null;

  /// A tap on a sign. [osm] is the limit read from OpenStreetMap right now.
  /// Tapping the active sign switches the own limit off.
  bool tap(int sign, SpeedLimit osm) {
    if (sign == _sign) {
      clear();
      return true;
    }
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
  void restore(int sign, SpeedLimit limit) {
    _sign = sign;
    _limit = limit;
    _osmSeen = SpeedLimit.unknown;
  }

  void clear() {
    _sign = null;
    _limit = SpeedLimit.unknown;
    _osmSeen = SpeedLimit.unknown;
  }

  /// A value that is not shown (conditional) counts as not read.
  SpeedLimit _known(SpeedLimit osm) => osm.showable ? osm : SpeedLimit.unknown;
}
