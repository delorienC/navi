import 'dart:math' as math;

/// What a speeding ticket for a car would cost (BKatV, Anlage, Tabelle 1c,
/// status 2021). Only for the playful "this would have been your fine" display.
class Fine {
  /// Index of the step in the table, 0 is the lowest.
  final int tier;
  final int euro;
  final int points;

  /// Months of driving ban, 0 for none.
  final int banMonths;

  const Fine(this.tier, this.euro, this.points, this.banMonths);

  @override
  bool operator ==(Object other) =>
      other is Fine &&
      other.tier == tier &&
      other.euro == euro &&
      other.points == points &&
      other.banMonths == banMonths;

  @override
  int get hashCode => Object.hash(tier, euro, points, banMonths);

  @override
  String toString() => 'Fine($euro EUR, $points P, $banMonths M)';
}

/// Last km/h over the limit of each step; the last step is open ended.
const List<int> fineStepEnds = [10, 15, 20, 25, 30, 40, 50, 60, 70];

// euro, points, ban months per step.
const List<List<int>> _town = [
  [30, 0, 0],
  [50, 0, 0],
  [70, 0, 0],
  [115, 1, 0],
  [180, 1, 0],
  [260, 2, 1],
  [400, 2, 1],
  [560, 2, 2],
  [700, 2, 3],
  [800, 2, 3],
];
const List<List<int>> _country = [
  [20, 0, 0],
  [40, 0, 0],
  [60, 0, 0],
  [100, 1, 0],
  [150, 1, 0],
  [200, 1, 0],
  [320, 2, 1],
  [480, 2, 1],
  [600, 2, 2],
  [700, 2, 3],
];

/// Up to this limit (km/h) a road counts as inside a town.
const int townLimitMax = 50;

/// km/h over the limit after the tolerance of a real measurement: 3 km/h up to
/// 100 km/h, above it 3 percent (rounded up). 0 or less means no offence.
int overBy(double measuredKmh, int limit) {
  final tolerance = measuredKmh <= 100
      ? 3.0
      : (measuredKmh * 0.03).ceilToDouble();
  return (measuredKmh - tolerance).floor() - limit;
}

/// Step of the table for [over] km/h (over must be above 0).
int fineTierOf(int over) {
  final i = fineStepEnds.indexWhere((end) => over <= end);
  return i < 0 ? fineStepEnds.length : i;
}

Fine fineForTier(int tier, {required bool inTown}) {
  final r = (inTown ? _town : _country)[tier];
  return Fine(tier, r[0], r[1], r[2]);
}

/// Follows the speed and gives the fine for it. The step only changes when the
/// overshoot is 1 km/h beyond the step border, so the display does not flicker
/// at a border.
class FineTracker {
  int? _tier;

  /// The fine now, or null when there is nothing to pay (no limit, not over).
  Fine? update(double kmh, int? limit) {
    if (limit == null) return _tier = null;
    final over = overBy(kmh, limit);
    if (over <= 0) return _tier = null;
    final t = _tier;
    var next = fineTierOf(over);
    if (t != null && next != t) {
      final upper = t < fineStepEnds.length ? fineStepEnds[t] : null;
      final lower = t > 0 ? fineStepEnds[t - 1] + 1 : 1;
      final stays =
          (upper == null || over <= upper + 1) &&
          over >= math.max(1, lower - 1);
      if (stays) next = t;
    }
    _tier = next;
    return fineForTier(next, inTown: limit <= townLimitMax);
  }
}
