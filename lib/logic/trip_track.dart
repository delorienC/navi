import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// The way just driven, and how it goes on behind the places where something was put in:
/// the check page draws it. Nothing is kept but the last [before] metres.
class TripTrack {
  static const before = 90.0, after = 30.0, _step = 5.0;

  final _points = <LatLng>[];

  /// The entries whose way still grows, with the metres driven since.
  final _open = <int, double>{};

  /// Another entry at the newest place; gives the way to it.
  List<LatLng> begin(int id) {
    if (_points.length < 2) return const [];
    _open[id] = 0;
    return [..._points];
  }

  /// The car is at [at]; gives the entries whose way goes on to there.
  Iterable<int> add(LatLng at) {
    final step = _points.isEmpty ? 0.0 : distanceMeters(_points.last, at);
    if (_points.isNotEmpty && step < _step) return const [];
    if (step > 2 * before) clear(); // a jump: what lies between is not known
    _points.add(at);
    var length = cumulativeDistances(_points).last;
    while (length > before && _points.length > 2) {
      length -= distanceMeters(_points[0], _points[1]);
      _points.removeAt(0);
    }
    final grown = _open.keys.toList();
    _open.updateAll((_, metres) => metres + step);
    _open.removeWhere((_, metres) => metres >= after);
    return grown;
  }

  bool grows(int id) => _open.containsKey(id);

  void clear() {
    _points.clear();
    _open.clear();
  }
}
