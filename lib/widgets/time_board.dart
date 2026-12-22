import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/time_window.dart';
import '../texts_game.dart';
import '../texts_length.dart';
import '../texts_timed.dart';
import 'palette.dart';

/// Size of the board under the big sign and under the sign on the map (Susi).
const double bigBoardWidth = 72, bigBoardHeight = 24;
const double mapBoardWidth = 40, mapBoardHeight = 16;
const double listBoardHeight = 18;
const double restBoardWidth = 72, restBoardHeight = 22;

/// The additional board of a limit with hours, like the German one: white,
/// black border, black bold text. [short] drops the word "Uhr" (map).
class TimeBoard extends StatelessWidget {
  final TimeWindow window;
  final bool short;

  /// Under a sign of the list: the width of that sign; then without "Uhr".
  final double? narrow;

  const TimeBoard({super.key, required this.window, this.short = false, this.narrow});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: TimedTexts.signSemantics(window),
      excludeSemantics: true,
      child: Container(
        width: narrow ?? (short ? mapBoardWidth : bigBoardWidth),
        height: narrow != null ? listBoardHeight : (short ? mapBoardHeight : bigBoardHeight),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: ink, width: narrow != null || short ? 1.5 : 2),
        ),
        child: FittedBox(
          // The text fills the board, as on a real additional sign.
          fit: BoxFit.contain,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(short || narrow != null ? window.label : window.labelUhr,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 14, height: 1, fontWeight: FontWeight.w800, color: ink)),
          ),
        ),
      ),
    );
  }
}

/// The metres left, rounded up in steps that get finer towards the end: 100 m
/// from a kilometre on, then 50 m, below 100 m 10 m (Susi). Never 0.
int restMeters(double left) {
  final step = left > 1000 ? 100 : (left > 100 ? 50 : 10);
  return math.max(1, (left / step).ceil()) * step;
}

/// In steps of 100 m, so a screen reader is not told every change (Diana).
int restSpokenMeters(double left) => math.max(1, (left / 100).ceil()) * 100;

/// How much of a sign or limit with a length is left, counting down: a white
/// additional sign. "noch" sets it apart from the way to a sign ahead. The
/// letters keep their height and are narrowed to fit, as on the road sign.
class RestBoard extends StatelessWidget {
  final double left;

  const RestBoard({super.key, required this.left});

  static const _style = TextStyle(fontSize: 14, height: 1, fontWeight: FontWeight.w800, color: ink);
  static const _border = 2.0, _padding = 1.0;

  @override
  Widget build(BuildContext context) {
    final text = LengthTexts.restShown(restMeters(left));
    final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(_style)),
        textDirection: TextDirection.ltr)
      ..layout();
    final narrow = math.min(1.0, (restBoardWidth - 2 * (_border + _padding)) / painter.width);
    painter.dispose();
    return Container(
      width: restBoardWidth,
      height: restBoardHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: ink, width: _border),
      ),
      child: OverflowBox(
        maxWidth: double.infinity,
        child: Transform.scale(
          scaleX: narrow,
          child: Text(text,
              maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling, style: _style),
        ),
      ),
    );
  }
}

/// The widest "150 m hinter dir" gets.
const behindBoardMaxWidth = 120.0;

/// Where "minus ... Meter" has put an entry: how far behind the car it lies.
/// It begins at the edge of the sign above, [signSize] dp wide, that is away
/// from the screen's edge, and reaches as far as its text needs (Susi): from
/// the left edge in landscape (list at the left), from the right in portrait.
class BehindBoard extends StatelessWidget {
  final int meters;
  final double signSize;

  const BehindBoard({super.key, required this.meters, required this.signSize});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: signSize,
        height: restBoardHeight,
        child: OverflowBox(
          alignment: MediaQuery.orientationOf(context) == Orientation.landscape
              ? Alignment.centerLeft
              : Alignment.centerRight,
          minWidth: 0,
          maxWidth: behindBoardMaxWidth,
          child: Semantics(
            label: GameTexts.behindSemantics(meters),
            excludeSemantics: true,
            child: Container(
              height: restBoardHeight,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: ink, width: 2),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(GameTexts.behindShown(meters),
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 14, height: 1, fontWeight: FontWeight.w800, color: ink)),
              ),
            ),
          ),
        ),
      );
}

