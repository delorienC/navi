import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/own_marks.dart';
import '../texts_own_marks.dart';
import '../texts_timed.dart';
import 'tempo_sign.dart';
import 'time_board.dart';

/// Size of an own limit sign on the map (Susi).
const double ownMarkSize = 32;

/// Room one mark takes on the map: the sign and its outer ring and shadow.
const double ownMarkBox = ownMarkSize + 8;

/// Extra room above and below a mark with a board (hours) under it.
const double ownMarkBoardRoom = 18;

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
    final hours = mark.window;
    // Outside its hours the sign is grey: it holds nothing now.
    final off = hours != null && !hours.contains(DateTime.now());
    final sign = Center(
      child: TempoSign(
        sign: lifted ? liftSign : mark.kmh,
        state: off ? TempoSignState.grey : TempoSignState.active,
        diameter: size,
        semanticsLabel: '',
        onTap: () {},
      ),
    );
    final base = lifted ? OwnMarkTexts.liftedSemantics : OwnMarkTexts.semantics(mark.kmh);
    return Semantics(
      label: hours == null ? base : '$base ${TimedTexts.semantics(mark.kmh, hours)}',
      excludeSemantics: true,
      child: IgnorePointer(
        child: hours == null
            ? sign
            : Stack(alignment: Alignment.center, children: [
                sign,
                Positioned(bottom: 0, child: TimeBoard(window: hours, short: true)),
              ]),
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
            height: m.window == null ? ownMarkBox : ownMarkBox + 2 * ownMarkBoardRoom,
            rotate: true, // readable on a turned map
            child: OwnMarkSign(mark: m)),
    ]);
  }
}
