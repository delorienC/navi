import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../texts_offline.dart';
import '../texts_parking.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import '../services/navigation_engine.dart';
import '../services/parking.dart';
import '../texts_screen.dart';
import 'maneuver_icon.dart';
import 'palette.dart';

/// Sizes the instruction is tried in, largest first; never below the last.
const _sizes = [22.0, 20.0, 18.0, 16.0];
const _maxLines = 4;
const _lineHeight = 1.2;

/// The largest size from [_sizes] at which [text] fits [width] x [height]
/// within [_maxLines] lines; the smallest one if none fits.
double instructionSize(String text, double width, double height) {
  for (final size in _sizes) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style(size)),
      textDirection: TextDirection.ltr,
      maxLines: _maxLines,
    )..layout(maxWidth: width);
    if (!painter.didExceedMaxLines && painter.height <= height) return size;
  }
  return _sizes.last;
}

TextStyle _style(double size) =>
    TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w600, height: _lineHeight);

/// The green banner in the landscape column: as high as its content, never
/// higher than [maxHeight]. The instruction shrinks to 16 sp before it is cut,
/// and screen readers always get the whole text.
class LandscapeBanner extends StatelessWidget {
  final NavState nav;
  final TravelMode mode;
  final double maxHeight;

  /// Along a grey way to a place to park.
  final ParkingKind? parking;
  final double? away;

  /// From this height on the following manoeuvre is shown too.
  static const thenMinHeight = 120.0;

  const LandscapeBanner({
    super.key,
    required this.nav,
    required this.mode,
    required this.maxHeight,
    this.parking,
    this.away,
  });

  @override
  Widget build(BuildContext context) {
    final step = nav.nextStep;
    final after = nav.stepAfter;
    final park = parking;
    final text = nav.quietNext
        ? OfflineTexts.keepGoing
        : park != null && step?.maneuver.type == 'arrive'
        ? ParkingTexts.ahead(park)
        : nextInstruction(step, mode: mode);
    final showThen = maxHeight >= thenMinHeight && showsThen(step, after, quiet: nav.quietAfter, speed: nav.speed);
    return LayoutBuilder(
      builder: (context, box) {
        final textWidth = box.maxWidth - 20 - 64 - 10;
        final thenHeight = showThen ? 28.0 : 0.0;
        final room = math.max(
          0.0,
          maxHeight - 20 - thenHeight - (parking != null ? MediaQuery.textScalerOf(context).scale(14) * 1.5 : 0),
        );
        final size = instructionSize(text, textWidth, room);
        final lines = math.max(1, math.min(_maxLines, (room / (size * _lineHeight)).floor()));
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.min(84, maxHeight), maxHeight: maxHeight),
          child: Material(
            elevation: 6,
            color: parking != null ? neutralGrey : navGreen,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ManeuverIcon(nav.quietNext ? null : step?.maneuver, color: Colors.white, size: 40),
                        if (!nav.quietNext) // no distance to a turn that is not shown
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatDistance(nav.distanceToNext),
                              softWrap: false,
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (park != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              ParkingTexts.onWayFrom(away),
                              maxLines: 1,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                            ),
                          ),
                        Semantics(
                          label: text,
                          excludeSemantics: true,
                          child: Text(
                            text,
                            key: const ValueKey('landscape-instruction'),
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            style: _style(size),
                          ),
                        ),
                        if (showThen)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Text(ScreenTexts.then, style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 14)),
                                const SizedBox(width: 8),
                                ManeuverIcon(after!.maneuver, color: const Color(0xCCFFFFFF), size: 24),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
