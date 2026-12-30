part of 'sign_game.dart';

/// The points for what is no sign, and those given or taken after the trip.
extension SignGamePoints on SignGame {
  /// One point more or less after the trip, from the check page.
  void grant([int by = 1]) {
    final today = _day == _today;
    if ((today ? _points : 0) + by < 0) return;
    if (!today) {
      _day = _today;
      _points = 0;
    }
    _points += by;
    final s = _tripScore;
    if (s != null) _tripScore = (signs: math.max(0, s.signs + by), corrections: s.corrections, today: _points);
    _changed();
    _save();
  }

  /// Takes the point of the input [key] near [at] away; returns how to give
  /// it back, null if it had none.
  void Function()? revokeCounted(String key, LatLng at) {
    String? best;
    var nearest = SignGame.deleteWithin * 3;
    for (final c in _counted) {
      final p = c.split('|');
      if (p.length != 4 || p[0] != key) continue;
      final d = distanceMeters(LatLng(double.parse(p[1]), double.parse(p[2])), at);
      if (d <= nearest) (best, nearest) = (c, d);
    }
    if (best == null) return null;
    final entry = best;
    _counted.remove(entry);
    grant(-1);
    return () {
      _counted.add(entry);
      grant();
    };
  }

  /// A limit, town or roadworks input ([key], e.g. "limit 50") also gives a
  /// point, once per place and direction. Returns what to hand to [uncount],
  /// null if it did not count.
  Future<String?> count(String key, LatLng at, double? bearing) async {
    await load();
    for (final c in _counted) {
      final p = c.split('|');
      if (p.length != 4 || p[0] != key) continue;
      final there = LatLng(double.parse(p[1]), double.parse(p[2]));
      if (distanceMeters(there, at) <= SignGame.sameWithin && RoadSign.sameWay(double.tryParse(p[3]), bearing)) {
        return null;
      }
    }
    final entry = '$key|${at.latitude}|${at.longitude}|${bearing ?? ''}';
    _counted.add(entry);
    if (_counted.length > SignGame._maxEntries) _counted.removeAt(0);
    _score(signs: 1);
    return entry;
  }

  void uncount(String entry) {
    if (_counted.remove(entry)) _score(signs: -1);
  }
}
