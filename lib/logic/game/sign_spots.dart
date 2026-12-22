import 'package:latlong2/latlong.dart';

import '../../services/geo_math.dart';
import 'road_sign.dart';
import 'sign_kind.dart';

/// How far before a sign the column shows it, in the country and in a town.
const showBefore = 500.0;
const showBeforeInTown = 300.0;

/// How long it stays after the car has passed it.
const showAfter = 100.0;

/// Signs closer together than this are one place.
const _samePlace = 30.0;

/// The places of [signs] to show at [me], driving towards [heading]: nearest
/// first, at most [max].
List<SignSpot> signSpotsNear(List<RoadSign> signs, LatLng me, double? heading,
    {bool inTown = false, int max = 2}) {
  final before = inTown ? showBeforeInTown : showBefore;
  final near = <({RoadSign sign, double meters, bool behind})>[];
  for (final s in signs) {
    final meters = distanceMeters(me, s.at);
    if (meters > before || !RoadSign.sameWay(s.bearing, heading)) continue;
    final behind =
        heading != null && meters > 5 && !RoadSign.sameWay(bearingDegrees(me, s.at), heading, within: 90);
    if (meters > showAfter && (behind || heading == null)) continue;
    near.add((sign: s, meters: meters, behind: behind));
  }
  near.sort((a, b) => a.meters.compareTo(b.meters));
  final spots = <SignSpot>[];
  for (final n in near) {
    final i = spots.indexWhere((p) => distanceMeters(p.signs.first.at, n.sign.at) <= _samePlace);
    if (i < 0) {
      spots.add((signs: [n.sign], meters: n.meters, behind: n.behind));
    } else if (n.sign.kind == SignKind.trafficLight) {
      spots[i].signs.insert(0, n.sign);
    } else {
      spots[i].signs.add(n.sign);
    }
  }
  return spots.take(max).toList();
}
