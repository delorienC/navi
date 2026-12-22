import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../services/town_gate.dart';
import '../texts_town.dart';
import 'town_sign.dart';

/// Width of a border sign on the map (Susi); the height is three quarters.
const double townGateWidth = 36;

/// Closer than this on the screen, only the newer of two borders shows.
const double townGateGap = 40;

/// The borders that fit on the screen without overlapping; [gates] come
/// oldest first and the newest of two close ones stays.
List<TownGate> visibleGates(List<TownGate> gates, MapCamera camera) {
  final kept = <TownGate>[];
  final spots = <Offset>[];
  for (final g in gates.reversed) {
    final p = camera.latLngToScreenOffset(g.at);
    if (spots.any((q) => (q - p).distance < townGateGap)) continue;
    kept.add(g);
    spots.add(p);
  }
  return kept;
}

/// The town borders of the driver on the map: the yellow town sign where the
/// car drives into the town, crossed where it drives out. Not tappable.
class TownGatesLayer extends StatelessWidget {
  final List<TownGate> gates;

  /// The driving direction, null when unknown (then the plain sign shows).
  final double? heading;

  const TownGatesLayer({super.key, required this.gates, this.heading});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MarkerLayer(markers: [
      for (final g in visibleGates(gates, camera))
        Marker(
          point: g.at,
          width: townGateWidth + 8,
          height: townGateWidth * 0.75 + 8,
          rotate: true,
          child: _GateSign(entering: g.entering(heading)),
        ),
    ]);
  }
}

class _GateSign extends StatelessWidget {
  final bool entering;

  const _GateSign({required this.entering});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: entering ? TownTexts.borderStartSemantics : TownTexts.borderEndSemantics,
      excludeSemantics: true,
      child: IgnorePointer(
        child: Center(child: TownSign(width: townGateWidth, ended: !entering)),
      ),
    );
  }
}
