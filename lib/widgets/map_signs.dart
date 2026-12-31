import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/game/road_sign.dart';
import '../logic/game/sign_kind.dart';
import '../logic/navi_controller.dart';
import '../logic/own_marks.dart';
import '../logic/provided_signs.dart';
import '../logic/speed_watch.dart';
import '../services/geo_math.dart';
import '../services/town_gate.dart';
import '../texts_town.dart';
import 'own_mark.dart';
import 'provided_sign.dart';
import 'sign_groups_layer.dart';
import 'sign_icon.dart';
import 'town_sign.dart';

/// A sign said on this trip stays on the map this near the car (m), also where
/// the way is not known: said and not shown looks like not understood.
const freshSignNear = 80.0;

/// A sign goes from the map once the car is this far past it (m).
const _passed = 10.0;

/// An own limit in a group: smaller, so that its blue ring covers no neighbour.
const _limitSize = 28.0;

/// The turn of the kinds in a group; the others come after them.
const _ranks = {
  SignKind.trafficLightHere: 2,
  SignKind.trafficLight: 2,
  SignKind.stop: 3,
  SignKind.priority: 4,
  SignKind.priorityRoad: 4,
  SignKind.giveWay: 4,
  SignKind.railCrossing: 5,
  SignKind.zebra: 6,
};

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

/// The yellow town sign where the car drives into the town, crossed where it
/// drives out; [heading] null: unknown, then the plain sign.
MapSign gateSign(TownGate g, double? heading) {
  final entering = g.entering(heading);
  final label = entering ? TownTexts.borderStartSemantics : TownTexts.borderEndSemantics;
  return MapSign(
    at: g.at,
    kind: 'town',
    rank: 0,
    label: label,
    child: Semantics(
      label: label,
      excludeSemantics: true,
      child: TownSign(width: SignGroupsLayer.cell, ended: !entering),
    ),
  );
}

MapSign limitSign(OwnMark m) {
  final hours = m.window != null;
  return MapSign(
    at: m.at,
    kind: 'limit',
    rank: 1,
    label: OwnMarkSign.label(m),
    tall: hours,
    child: hours
        // Its box is higher than the sign and the board: the sign goes to the top.
        ? OverflowBox(
            maxWidth: ownMarkBox,
            maxHeight: ownMarkBox + 2 * ownMarkBoardRoom,
            alignment: Alignment.topCenter,
            child: Transform.translate(
              offset: const Offset(0, -(ownMarkBox + 2 * ownMarkBoardRoom - SignGroupsLayer.cell) / 2),
              child: OwnMarkSign(mark: m, size: _limitSize),
            ),
          )
        : OwnMarkSign(mark: m, size: _limitSize),
  );
}

MapSign gameSign(RoadSign s) => MapSign(
  at: s.at,
  kind: s.kind,
  rank: _ranks[s.kind] ?? 7,
  label: s.kind.semantics,
  child: SignIcon(kind: s.kind, size: SignGroupsLayer.cell, label: s.kind.semantics),
);

MapSign providedSign(ProvidedSign p) => MapSign(
  at: p.at,
  kind: p.kind ?? 'limit',
  rank: p.kind == null ? 1 : _ranks[p.kind]!,
  label: ProvidedSignBoard.label(p),
  provided: true,
  child: ProvidedSignBoard(provided: p),
);
