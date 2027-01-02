import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'road_report.dart';
import 'turn_detector.dart';

/// The way driven through the open roadworks, from their mark on: so long are they until
/// the driver or the camera sees their end. Nothing is guessed: once the car has turned
/// off, or the position was lost for long, their length stays unknown.
class WorksStretch {
  static const _keepEvery = 25.0, _gap = 1000.0, _most = 50000.0;

  final _way = <LatLng>[];
  final _turns = TurnDetector();
  String? _id;
  int? _meters;
  double _driven = 0;
  LatLng? _last;
  bool _lost = false;

  /// The car is at the mark of [r] now.
  void begin(RoadReport r) {
    _id = r.id;
    _way
      ..clear()
      ..add(r.position);
    _turns.reset();
    _turns.markStart();
    _meters = _last = null;
    _driven = 0;
    _lost = false;
  }

  /// Their sign says that they are [meters] long.
  void lasts(int meters) => _meters = meters;

  /// One fix in [r]. True once they are over, as their sign says how long they are.
  bool drive(RoadReport r, LatLng pos, double speedMs, int? wayId) {
    if (r.id != _id || _lost) return false;
    final last = _last ?? r.position, step = distanceMeters(last, pos), along = r.bearing;
    // Their mark may still lie a little ahead.
    if (_last == null && along != null && step > 1 && angleBetween(along, bearingDegrees(last, pos)) > 90) return false;
    _last = pos;
    if (step > _gap || _turns.update(pos, speedMs, wayId: wayId)) {
      _lost = true;
      return false;
    }
    _driven += step;
    if (_driven > _most) _lost = true; // their end was missed
    if (distanceMeters(_way.last, pos) >= _keepEvery) _way.add(pos);
    final meters = _meters;
    return meters != null && _driven >= meters;
  }

  /// The way through [r] up to [to]; empty if it is not known.
  List<LatLng> upTo(RoadReport r, LatLng to) {
    if (r.id != _id || _lost) return const [];
    final way = [..._way, if (distanceMeters(_way.last, to) >= 1) to];
    return lineLength(way) < _keepEvery ? const [] : way;
  }
}

double lineLength(List<LatLng> line) => line.length < 2 ? 0 : cumulativeDistances(line).last;
