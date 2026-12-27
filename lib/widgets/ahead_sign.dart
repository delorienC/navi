import 'package:material_ui/material_ui.dart';

import '../logic/ahead_tracker.dart';
import '../logic/own_limit.dart';
import '../texts_ahead.dart';
import 'palette.dart';
import 'speed_widgets.dart';
import 'tempo_sign.dart';

/// The small sign in the strip "ahead": white disc, red ring, the number; a
/// blue outer ring when the driver entered the limit, the lifting sign when
/// the driver's limit ends. Not tappable.
class AheadSign extends StatelessWidget {
  final AheadHint hint;
  final double size;
  const AheadSign({super.key, required this.hint, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final spot = hint.spot;
    if (spot.kind == AheadKind.limitEnds) {
      return IgnorePointer(
        child: SizedBox(
          width: size,
          height: size,
          child: TempoSign(
            sign: liftSign,
            state: TempoSignState.active,
            diameter: size,
            semanticsLabel: AheadTexts.titleLimitEnds,
            onTap: () {},
          ),
        ),
      );
    }
    // The blue ring of an own limit lies around the red one, which stays whole.
    final disc = spot.own ? size - 4 : size;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      foregroundDecoration: spot.own
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: routeBlue, width: 2),
            )
          : null,
      child: Container(
        width: disc,
        height: disc,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: hazardRed, width: disc * limitRingWidth),
        ),
        child: LimitNumber(kmh: spot.kmh!, size: disc),
      ),
    );
  }
}
