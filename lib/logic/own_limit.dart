import '../services/road_class.dart';
import '../services/speed_limit.dart';

/// Sign value for "Aufhebung": all limits on the stretch are lifted.
const int liftSign = 0;

/// The signs offered for a road class, in the order shown; [liftSign] is the
/// lifting sign.
List<int> tempoSigns(RoadClass roadClass) => switch (roadClass) {
      RoadClass.urban => const [30, 50, 60, 70],
      RoadClass.rural => const [60, 70, 80, 100, liftSign],
      RoadClass.motorway => const [100, 120, 130, liftSign],
    };

/// The sign that opens all other values ("Mehr").
const int moreSign = -1;

/// The values behind [moreSign] (layout by Susi).
const List<int> moreSigns = [60, 80, 120, 130, liftSign];

/// The row to show: the signs of the road class when it is known; when it is
/// only guessed from the speed (a driver too fast in town would lose 30 and
/// 50), a fixed row with the common values and [moreSign] for the rest.
List<int> signRow(RoadClass roadClass, {required bool guessed}) =>
    guessed ? const [30, 50, 70, 100, moreSign] : tempoSigns(roadClass);

/// What lifting means: 100 on a rural road, no limit on a motorway. In a town
/// it is the town limit of 50.
SpeedLimit liftedLimit(RoadClass roadClass) => switch (roadClass) {
      RoadClass.urban => const SpeedLimit.kmh(50),
      RoadClass.rural => const SpeedLimit.kmh(100),
      RoadClass.motorway => SpeedLimit.none,
    };

/// A limit the driver set by tapping a sign. It is valid from that moment
/// until the navigation ends. If the limit read from OpenStreetMap changes
/// afterwards, the sign blinks for [blinkFor]: tapping it keeps the own value,
/// otherwise the OpenStreetMap value applies again.
class OwnLimit {
  final DateTime Function() _now;
  final Duration blinkFor;

  int? _sign;
  SpeedLimit _limit = SpeedLimit.unknown;
  SpeedLimit _osmSeen = SpeedLimit.unknown;
  RoadClass? _roadSeen;
  DateTime? _blinkSince;

  OwnLimit(this._now, {this.blinkFor = const Duration(seconds: 10)});

  /// The tapped sign ([liftSign] for lifting), null if none is set.
  int? get sign => _sign;

  /// The limit to apply instead of the OpenStreetMap value, null if none is set.
  SpeedLimit? get limit => _sign == null ? null : _limit;

  bool get active => _sign != null;

  bool get blinking => _blinkSince != null;

  /// Time left of the blinking, zero if it does not blink.
  Duration get blinkLeft {
    final since = _blinkSince;
    if (since == null) return Duration.zero;
    final left = blinkFor - _now().difference(since);
    return left.isNegative ? Duration.zero : left;
  }

  /// A tap on a sign. [osm] is the limit read from OpenStreetMap right now.
  /// Tapping the active sign switches the own limit off, unless it blinks:
  /// then the own value stays. Returns true if something changed.
  bool tap(int sign, RoadClass roadClass, SpeedLimit osm) {
    if (sign == _sign && !blinking) {
      clear();
      return true;
    }
    if (sign != _sign) {
      _sign = sign;
      _limit = sign == liftSign ? liftedLimit(roadClass) : SpeedLimit.kmh(sign);
    }
    _blinkSince = null;
    _osmSeen = _known(osm);
    _roadSeen = roadClass;
    return true;
  }

  /// Looks at the current OpenStreetMap value (call it with every position
  /// fix) and at the time. [road] is the road class when it is known from the
  /// map or the route, null when it is only guessed from the speed: a known
  /// change of class (town to motorway) makes the sign blink as well, even
  /// without a limit from OpenStreetMap. Returns true if something changed.
  bool observe(SpeedLimit osm, {RoadClass? road}) {
    var changed = _expire();
    if (_sign == null) return changed;
    if (road != null) {
      final before = _roadSeen;
      _roadSeen = road;
      if (before != null && before != road && _blinkSince == null) {
        _blinkSince = _now();
        changed = true;
      }
    }
    final seen = _known(osm);
    if (seen.kind == SpeedLimitKind.unknown || seen == _osmSeen) return changed;
    final first = _osmSeen.kind == SpeedLimitKind.unknown;
    _osmSeen = seen;
    if (first) return changed;
    if (seen == _limit) return changed; // the data now agrees: nothing to correct
    if (_blinkSince == null) {
      _blinkSince = _now();
      changed = true;
    }
    return changed;
  }

  /// Ends the blinking if its time is over. Returns true if the own limit went.
  bool _expire() {
    if (_blinkSince == null || blinkLeft > Duration.zero) return false;
    clear();
    return true;
  }

  /// Checks the time alone, for a timer. Returns true if something changed.
  bool tick() => _expire();

  /// Sets a stored value back; the OpenStreetMap value is read afresh.
  void restore(int sign, SpeedLimit limit) {
    _sign = sign;
    _limit = limit;
    _osmSeen = SpeedLimit.unknown;
    _roadSeen = null;
    _blinkSince = null;
  }

  void clear() {
    _sign = null;
    _limit = SpeedLimit.unknown;
    _osmSeen = SpeedLimit.unknown;
    _roadSeen = null;
    _blinkSince = null;
  }

  /// A value that is not shown (conditional) counts as not read.
  SpeedLimit _known(SpeedLimit osm) => osm.showable ? osm : SpeedLimit.unknown;
}
