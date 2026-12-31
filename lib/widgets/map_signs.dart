import 'package:latlong2/latlong.dart';

import '../logic/game/road_sign.dart';
import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../logic/own_marks.dart';
import '../logic/provided_signs.dart';
import '../logic/speed_watch.dart';
import '../services/geo_math.dart';
import '../services/town_gate.dart';
import '../texts_own_marks.dart';
import '../texts_town.dart';
import 'own_mark.dart';
import 'sign_dots_layer.dart';

/// A sign said on this trip stays on the map this near the car (m), also where
/// the way is not known: said and not shown looks like not understood.
const freshSignNear = 80.0;

/// A sign goes from the map once the car is this far past it (m).
const _passed = 10.0;

/// What stands on the way of the car, in its direction: the signs of the
/// driver, the newest first, and then those of OpenStreetMap.
List<MapSign> mapSigns(NaviController c) {
  final me = c.me;
  bool near(LatLng at) => me != null && distanceMeters(at, me) <= freshSignNear;
  bool fresh(RoadSign s) => c.game.isFresh(s) && c.game.scored(s) && near(s.at);
  bool comes(LatLng at, double? bearing) => (c.way.ahead(at, bearing) ?? double.negativeInfinity) >= -_passed;
  final gates = [
    for (final g in c.limits.townGates.reversed)
      if (comes(g.at, g.inward) || comes(g.at, (g.inward + 180) % 360)) g,
  ];
  final marks = [
    for (final m in c.limits.marks)
      if (m.current && near(m.at) || comes(m.at, m.bearing)) m,
  ];
  final own = [
    if (c.game.shows)
      for (final s in c.game.signs.reversed)
        if (comes(s.at, s.bearing) || fresh(s)) s,
  ];
  final provided = [
    for (final p in c.way.providedSigns(
      ownLimits: [for (final g in gates) g.at, for (final m in marks) m.at],
      ownSigns: own,
    ))
      if (comes(p.at, null)) p,
  ];
  return [
    for (final g in gates) gateSign(g, c.heading),
    for (final m in marks) limitSign(m),
    for (final s in own) gameSign(s),
    for (final p in provided) providedSign(p),
  ];
}

/// The town sign where the car drives into the town or out of it; [heading]
/// null: unknown, then it is the beginning.
MapSign gateSign(TownGate g, double? heading) => MapSign(
  at: g.at,
  kind: 'town',
  label: g.entering(heading) ? TownTexts.borderStartSemantics : TownTexts.borderEndSemantics,
);

MapSign limitSign(OwnMark m) => MapSign(at: m.at, kind: 'limit', label: OwnMarkSign.label(m));

MapSign gameSign(RoadSign s) => MapSign(at: s.at, kind: s.kind, label: s.kind.semantics);

MapSign providedSign(ProvidedSign p) =>
    MapSign(at: p.at, kind: p.kind ?? 'limit', label: providedLabel(p), provided: true);

String providedLabel(ProvidedSign p) {
  final kind = p.kind, kmh = p.kmh;
  if (kind != null) return OwnMarkTexts.providedSemantics(kind.semantics);
  return kmh == liftSign ? OwnMarkTexts.providedLiftedSemantics : OwnMarkTexts.providedLimitSemantics(kmh!);
}
