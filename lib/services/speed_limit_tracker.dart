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
  int? _wayId;
  RoadClass? _roadClass;

  SpeedLimitTracker(this.index, {this.confirmations = 2});

  /// Limit currently shown. Unknown means: show nothing.
  SpeedLimit get current => _current;

  /// Class of the road last matched, null before the first match. It stays
  /// when a fix matches no road.
  RoadClass? get roadClass => _roadClass;

  /// Feeds one fix and returns the confirmed limit. [heading] is null when
  /// the device is standing still or the direction is not reliable.
  SpeedLimit update(LatLng position, double? heading) {
    final m = index.match(position, heading, preferWayId: _wayId);
    _wayId = m?.way.id;
    if (m != null) _roadClass = m.way.roadClass;
    final raw = m?.limit ?? SpeedLimit.unknown;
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

  void reset() {
    _current = SpeedLimit.unknown;
    _candidate = null;
    _candidateCount = 0;
    _wayId = null;
    _roadClass = null;
  }
}
