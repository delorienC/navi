import 'ahead_plans.dart';
import 'ahead_tracker.dart';

/// The limit ahead that the list of signs shows: the value, how far it is,
/// and whether the car is too fast to come to it in time.
class ListedLimit {
  final int kmh;
  final double left;

  /// The driver said it or saved it, it is not from the map.
  final bool own;
  final bool tooFast;
  const ListedLimit(this.kmh, this.left, {this.own = false, this.tooFast = false});
}

/// Places of the same limit closer than this (m) are one.
const _samePlace = 60.0;

/// The next limit ahead for the list, or null. [spots] are limits of the map
/// and of the driver ([AheadSpot.along] counted from [base]), [plans] what the
/// driver announced. The driver's word goes before the map; of two limits one
/// behind the other only the nearest shows; it shows from far enough to coast
/// to it ([AheadPlans.leadMeters], at least [least]). A limit in force is no
/// news.
ListedLimit? nextListedLimit({
  required List<AheadSpot> spots,
  required double base,
  required List<AheadPlan> plans,
  required double speedMs,
  required int? current,
  double least = AheadPlans.showFrom,
}) {
  final all = <ListedLimit>[
    for (final p in plans)
      if (p.kind == PlanKind.limit && p.left > 0 && p.kmh != current) ListedLimit(p.kmh!, p.left, own: true),
    for (final s in spots)
      if (s.kind == AheadKind.limit && s.kmh != null && s.kmh != current && s.own)
        ListedLimit(s.kmh!, s.along - base, own: true),
  ];
  for (final s in spots) {
    if (s.kind != AheadKind.limit || s.kmh == null || s.kmh == current || s.own) continue;
    final left = s.along - base;
    if (all.any((o) => o.own && (o.left - left).abs() < _samePlace)) continue;
    all.add(ListedLimit(s.kmh!, left));
  }
  ListedLimit? best;
  for (final l in all) {
    if (l.left <= 0) continue;
    if (best == null || l.left < best.left) best = l;
  }
  if (best == null || best.left > AheadPlans.leadMeters(speedMs, best.kmh, least: least)) return null;
  final tooFast = speedMs * 3.6 > best.kmh + 10 && best.left <= AheadPlans.brakeMeters(speedMs, best.kmh);
  return ListedLimit(best.kmh, best.left, own: best.own, tooFast: tooFast);
}
