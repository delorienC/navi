import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'map_menu.dart';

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
