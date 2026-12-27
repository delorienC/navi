import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// The way just driven, so a sign can be put back to where it stood: "minus
/// 20 Meter". Only the last [keep] metres are known.
class BackTrack {
  static const keep = 700.0;

  /// A jump further than this (m) is a gap: the way before it is forgotten.
  static const _gap = 250.0;

  final _fixes = <({LatLng at, double driven, DateTime time})>[];

  void add(LatLng at, DateTime time) {
    final last = _fixes.lastOrNull;
    final step = last == null ? 0.0 : distanceMeters(last.at, at);
    if (step > _gap) _fixes.clear();
    _fixes.add((at: at, driven: _fixes.isEmpty ? 0 : last!.driven + step, time: time));
    while (_fixes.last.driven - _fixes.first.driven > keep) {
      _fixes.removeAt(0);
    }
  }

  /// The place [meters] before the one at [time] (null: now) and how far the
  /// car has driven since; the oldest known place if the way is shorter.
  ({LatLng at, double driven})? back(double meters, {DateTime? time}) {
    if (_fixes.isEmpty) return null;
    final base = time == null
        ? _fixes.last
        : _fixes.lastWhere((f) => !f.time.isAfter(time), orElse: () => _fixes.first);
    return _place(base.driven - meters);
  }

  /// The place [meters] before [from], which the car has passed.
  ({LatLng at, double driven})? before(LatLng from, double meters) {
    if (_fixes.isEmpty) return null;
    return _place(_fixes.last.driven - drivenSince(from) - meters);
  }

  /// How far the car has driven since it was at [from].
  double drivenSince(LatLng from) {
    if (_fixes.isEmpty) return 0;
    var best = _fixes.first.driven;
    var nearest = distanceMeters(_fixes.first.at, from);
    for (var i = 1; i < _fixes.length; i++) {
      final a = _fixes[i - 1], b = _fixes[i];
      final length = b.driven - a.driven;
      if (length == 0) continue;
      // Where [from] lies between two fixes, by its distances to both.
      final da = distanceMeters(a.at, from), db = distanceMeters(b.at, from);
      final f = ((da * da - db * db) / (2 * length * length) + 0.5).clamp(0.0, 1.0);
      final at = LatLng(
        a.at.latitude + (b.at.latitude - a.at.latitude) * f,
        a.at.longitude + (b.at.longitude - a.at.longitude) * f,
      );
      final d = distanceMeters(at, from);
      if (d < nearest) (best, nearest) = (a.driven + length * f, d);
    }
    return _fixes.last.driven - best;
  }

  /// The way driven since [from], oldest first, without [from] itself.
  List<LatLng> since(LatLng from) {
    if (_fixes.isEmpty) return const [];
    final start = _fixes.last.driven - drivenSince(from);
    return [
      for (final f in _fixes)
        if (f.driven > start + 1) f.at,
    ];
  }

  /// The direction driven at [at], null if the way there is not known.
  double? bearingAt(LatLng at) {
    if (_fixes.isEmpty) return null;
    final there = _fixes.last.driven - drivenSince(at);
    final a = _place(there - 10).at, b = _place(there + 10).at;
    return distanceMeters(a, b) < 3 ? null : bearingDegrees(a, b);
  }

  ({LatLng at, double driven}) _place(double wanted) {
    final end = _fixes.last.driven;
    if (wanted <= _fixes.first.driven) return (at: _fixes.first.at, driven: end - _fixes.first.driven);
    for (var i = _fixes.length - 1; i > 0; i--) {
      final a = _fixes[i - 1], b = _fixes[i];
      if (a.driven > wanted) continue;
      final f = b.driven == a.driven ? 0.0 : ((wanted - a.driven) / (b.driven - a.driven)).clamp(0.0, 1.0);
      final at = LatLng(
        a.at.latitude + (b.at.latitude - a.at.latitude) * f,
        a.at.longitude + (b.at.longitude - a.at.longitude) * f,
      );
      return (at: at, driven: end - wanted);
    }
    return (at: _fixes.last.at, driven: 0);
  }
}
