import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/own_marks.dart';
import '../texts_own_marks.dart';
import 'tempo_sign.dart';

/// Size of an own limit sign on the map (Susi).
const double ownMarkSize = 32;

/// Room one mark takes on the map: the sign and its outer ring and shadow.
const double ownMarkBox = ownMarkSize + 8;

/// Signs closer than this (dp) on the screen do not overlap: the newest stays.
const ownMarkGap = 36.0;

/// An own limit on the map: the sign as at the bottom, set by the driver
/// (white, red ring, blue outer ring); the lifting sign for a lifted limit.
/// Not tappable.
class OwnMarkSign extends StatelessWidget {
  final OwnMark mark;
  final double size;

  const OwnMarkSign({super.key, required this.mark, this.size = ownMarkSize});

  @override
  Widget build(BuildContext context) {
    final lifted = mark.kmh < 0;
    return Semantics(
      label: lifted ? OwnMarkTexts.liftedSemantics : OwnMarkTexts.semantics(mark.kmh),
      excludeSemantics: true,
      child: IgnorePointer(
        child: Center(
          child: TempoSign(
            sign: lifted ? liftSign : mark.kmh,
            state: TempoSignState.active,
            diameter: size,
            semanticsLabel: '',
            onTap: () {},
          ),
        ),
      ),
    );
  }
}

/// The marks that fit on the screen without overlapping; [marks] come newest
/// first and the newest of two close ones stays.
List<OwnMark> visibleMarks(List<OwnMark> marks, MapCamera camera) {
  final kept = <OwnMark>[];
  final spots = <Offset>[];
  for (final m in marks) {
    final p = camera.latLngToScreenOffset(m.at);
    if (spots.any((q) => (q - p).distance < ownMarkGap)) continue;
    kept.add(m);
    spots.add(p);
  }
  return kept;
}

/// The own limits as a layer of the map; follows the camera.
class OwnMarksLayer extends StatelessWidget {
  final List<OwnMark> marks;

  const OwnMarksLayer({super.key, required this.marks});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MarkerLayer(markers: [
      for (final m in visibleMarks(marks, camera))
        Marker(
            point: m.at,
            width: ownMarkBox,
            height: ownMarkBox,
            rotate: true, // readable on a turned map
            child: OwnMarkSign(mark: m)),
    ]);
  }
}
