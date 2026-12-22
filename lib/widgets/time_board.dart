import 'package:material_ui/material_ui.dart';

import '../logic/time_window.dart';
import '../texts_timed.dart';
import 'palette.dart';

/// Size of the board under the big sign and under the sign on the map (Susi).
const double bigBoardWidth = 72, bigBoardHeight = 24;
const double mapBoardWidth = 40, mapBoardHeight = 16;
const double listBoardHeight = 18;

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
          border: Border.all(color: ink, width: 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(short || narrow != null ? window.label : window.labelUhr,
                maxLines: 1,
                style: TextStyle(fontSize: narrow != null ? 12 : (short ? 10 : 14), fontWeight: FontWeight.w800, color: ink)),
          ),
        ),
      ),
    );
  }
}
