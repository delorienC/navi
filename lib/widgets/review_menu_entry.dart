import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'map_menu.dart';
import 'palette.dart';
import 'round_button.dart';

/// "Schilder prüfen" under the game mode, only while entries wait.
List<MapMenuEntry> reviewMenuEntries(NaviController c) {
  final open = TripReview(c).open;
  if (open == 0) return const [];
  return [
    MapMenuEntry(
      icon: Icons.fact_check_outlined,
      tooltip: ReviewTexts.title,
      note: ReviewTexts.menuLine(open),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Badge(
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
      ),
    );
  }
}
