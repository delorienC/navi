import 'package:latlong2/latlong.dart';

import '../../services/geo_math.dart';
import 'road_sign.dart';
import 'sign_kind.dart';

/// How far before a sign the column shows it, in the country and in a town.
const showBefore = 500.0;
const showBeforeInTown = 300.0;
const showBeforeOnMotorway = 1500.0;

/// How long a sign the driver has just said stays after the car has passed it. Any
/// other goes when the car reaches it.
const showAfter = 100.0;

/// Signs closer together than this are one place.
const _samePlace = 30.0;

/// Metres to a sign on the way of the car (negative once passed), null if it
/// stands elsewhere.
typedef SignOnWay = double? Function(LatLng at, double? bearing);

/// The places of [signs] to show at [me], driving towards [heading]: first
/// those that hold now ([left] metres by sign id), then the nearest; at most
/// [max], and only those [onWay]. [said]: the ids of those the driver said on this
/// trip. A passed sign with a length is only shown while it holds.
List<SignSpot> signSpotsNear(
  List<RoadSign> signs,
  LatLng me,
  double? heading, {
  bool inTown = false,
  int max = 2,
  Map<int, double> left = const {},
  Set<int> said = const {},
  double? showFrom,
  SignOnWay? onWay,
}) {
  final before = showFrom ?? (inTown ? showBeforeInTown : showBefore);
  final near = <({RoadSign sign, double meters, bool behind})>[];
  for (final s in signs) {
    if (left.containsKey(s.id)) continue;
    // On the way of the car its metres count, not those through the air: where the way
    // makes a loop, a sign that comes much later may stand close by.
    final way = onWay?.call(s.at, s.bearing);
    if (onWay != null && way == null) continue;
    final meters = way?.abs() ?? distanceMeters(me, s.at);
    if (meters > before || way == null && !RoadSign.sameWay(s.bearing, heading)) continue;
    final behind = way != null
        ? way < -5
        : heading != null && meters > 5 && !RoadSign.sameWay(bearingDegrees(me, s.at), heading, within: 90);
    if (meters > showAfter && (behind || way == null && heading == null)) continue;
    if (behind && s.length != null) continue;
    if ((behind || meters <= 5) && !said.contains(s.id)) continue;
    near.add((sign: s, meters: meters, behind: behind));
  }
  near.sort((a, b) => a.meters.compareTo(b.meters));
  final spots = <SignSpot>[
    for (final s in signs)
      if (left[s.id] case final rest?) (signs: [s], meters: distanceMeters(me, s.at), behind: true, left: rest),
  ]..sort((a, b) => a.left!.compareTo(b.left!));
  for (final n in near) {
    final i = spots.indexWhere((p) => p.left == null && distanceMeters(p.signs.first.at, n.sign.at) <= _samePlace);
    if (i < 0) {
      spots.add((signs: [n.sign], meters: n.meters, behind: n.behind, left: null));
    } else if (n.sign.kind == SignKind.trafficLight || n.sign.kind == SignKind.trafficLightHere) {
      spots[i].signs.insert(0, n.sign);
    } else {
      spots[i].signs.add(n.sign);
    }
  }
  return spots.take(max).toList();
}
