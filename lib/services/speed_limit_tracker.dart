import 'package:latlong2/latlong.dart';

import 'road_class.dart';
import 'speed_limit.dart';
import 'speed_way.dart';

/// Turns single position fixes into a calm speed limit: a change only shows
/// after [confirmations] fixes in a row agree, so crossings do not flicker.
class SpeedLimitTracker {
  final SpeedWayIndex index;
  final int confirmations;

  SpeedLimit _current = SpeedLimit.unknown;
  SpeedLimit? _candidate;
  int _candidateCount = 0;
  SpeedWay? _way; // the road under the car
  SpeedWay? _valued; // the last one with a value
  (int, SpeedLimit, bool)? _gap; // the last answer of isGap
  RoadClass? _roadClass;

  SpeedLimitTracker(this.index, {this.confirmations = 2});

  /// Limit currently shown. Unknown means: show nothing.
  SpeedLimit get current => _current;

  /// Class of the road last matched, null before the first match. It stays
  /// when a fix matches no road.
  RoadClass? get roadClass => _roadClass;

  /// True on an exit or another slip road.
  bool get onSlipRoad => slipRoad ?? false;

  /// The same, null while no road is matched.
  bool? get slipRoad => _way?.isSlipRoad;

  /// Feeds one fix and returns the confirmed limit. [heading] is null when
  /// the device is standing still or the direction is not reliable.
  /// [margin]: how much closer another road must be to count, see
  /// [SpeedWayIndex.match].
  SpeedLimit update(LatLng position, double? heading, {double margin = SpeedWayIndex.stickMargin}) {
    final m = index.match(position, heading, prefer: _way, margin: margin);
    _way = m?.way;
    if (m != null) _roadClass = m.way.roadClass;
    var raw = m?.limit ?? SpeedLimit.unknown;
    if (raw.kind != SpeedLimitKind.unknown) {
      _valued = m!.way;
    } else if (m != null && heading != null && _bridges(m)) {
      raw = _current;
    }
    if (raw == _current) {
      _candidate = null;
      _candidateCount = 0;
      return _current;
    }
    if (raw == _candidate) {
      _candidateCount++;
    } else {
      _candidate = raw;
      _candidateCount = 1;
    }
    if (_candidateCount >= confirmations) {
      _current = raw;
      _candidate = null;
      _candidateCount = 0;
    }
    return _current;
  }

  /// A short piece without a value, on the same road, with the same limit behind it.
  bool _bridges(SpeedMatch m) {
    if (m.limit != SpeedLimit.unknown || !_current.showable || _valued?.kind != m.way.kind) return false;
    final known = _gap;
    if (known != null && known.$1 == m.way.id && known.$2 == _current) return known.$3;
    final gap = index.isGap(m, _current);
    _gap = (m.way.id, _current, gap);
    return gap;
  }

  /// Goes on where [old] was: a new route changes nothing about the road
  /// under the car.
  void takeOver(SpeedLimitTracker old) {
    _current = old._current;
    _way = old._way;
    _valued = old._valued;
    _roadClass = old._roadClass;
  }

  void reset() {
    _current = SpeedLimit.unknown;
    _candidate = null;
    _candidateCount = 0;
    _way = _valued = null;
    _gap = null;
    _roadClass = null;
  }
}
