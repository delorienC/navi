import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/own_marks.dart';
import '../texts_own_marks.dart';
import '../texts_timed.dart';
import 'tempo_sign.dart';
import 'time_board.dart';

/// Size of an own limit sign on the map.
const double ownMarkSize = 32;

/// Room one mark takes on the map: the sign and its outer ring and shadow.
const double ownMarkBox = ownMarkSize + 8;

/// Extra room above and below a mark with a board (hours) under it.
const double ownMarkBoardRoom = 18;

/// An own limit on the map: the sign as at the bottom, set by the driver
/// (white, red ring, blue outer ring); the lifting sign for a lifted limit.
/// Not tappable.
class OwnMarkSign extends StatelessWidget {
  final OwnMark mark;
  final double size;

  const OwnMarkSign({super.key, required this.mark, this.size = ownMarkSize});

  static String label(OwnMark mark) {
    final hours = mark.window;
    final base = mark.kmh < 0 ? OwnMarkTexts.liftedSemantics : OwnMarkTexts.semantics(mark.kmh);
    return hours == null ? base : '$base ${TimedTexts.semantics(mark.kmh, hours)}';
  }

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
    return Semantics(
      label: label(mark),
      excludeSemantics: true,
      child: IgnorePointer(
        child: hours == null
            ? sign
            : Stack(
                alignment: Alignment.center,
                children: [
                  sign,
                  Positioned(bottom: 0, child: TimeBoard(window: hours, short: true)),
                ],
              ),
      ),
    );
  }
}
