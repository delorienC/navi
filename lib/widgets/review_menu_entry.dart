import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'app_theme.dart';
import 'map_menu.dart';
import 'palette.dart';
import 'round_button.dart';
import 'trip_score_window.dart';

/// "Schilder prüfen" under the game mode; once all are answered those of the last days.
List<MapMenuEntry> reviewMenuEntries(NaviController c) {
  final open = TripReview(c).open;
  if (open == 0 && !TripReview(c).any) return const [];
  return [
    MapMenuEntry(
      icon: Icons.fact_check_outlined,
      tooltip: open == 0 ? ReviewTexts.recent : ReviewTexts.title,
      note: open == 0 ? null : ReviewTexts.menuLine(open),
      onTap: () => c.tripInputs.want(true),
    ),
  ];
}

/// The way to the check page on the plain map, which has no menu. Only there
/// while entries wait; brings its own distance to the button below.
class ReviewButton extends StatelessWidget {
  final NaviController controller;

  const ReviewButton(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final open = TripReview(controller).open;
    if (open == 0) return const SizedBox.shrink();
    return Badge(
      label: ExcludeSemantics(child: Text(open > 9 ? '9+' : '$open')),
      backgroundColor: hazardRed,
      textColor: Colors.white,
      largeSize: 24,
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      child: RoundButton(
        icon: Icons.fact_check_outlined,
        tooltip: '${ReviewTexts.title}, ${ReviewTexts.menuLine(open)}',
        onTap: () => controller.tripInputs.want(true),
      ),
    );
  }
}

/// The way to the signs of the last days in the sheet of the map view, also when all are
/// answered. Locked while the car drives.
class ReviewSheetButton extends StatelessWidget {
  final NaviController controller;

  const ReviewSheetButton(this.controller, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!TripReview(controller).any) return const SizedBox.shrink();
      final stands = controller.speed < TripScoreWindow.standingBelow;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: stands
                ? () {
                    Navigator.pop(context);
                    controller.tripInputs.want(true);
                  }
                : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text(ReviewTexts.recent, textAlign: TextAlign.center),
          ),
          if (!stands)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(ReviewTexts.standOnly, style: TextStyle(color: context.softTextColor)),
            ),
        ],
      );
    },
  );
}
