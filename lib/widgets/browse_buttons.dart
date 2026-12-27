import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../texts.dart';
import '../logic/trip_review.dart';
import '../texts_screen.dart';
import 'legend_sheet.dart';
import 'palette.dart';
import 'parking_list.dart';
import 'review_menu_entry.dart';
import 'round_button.dart';

/// The round buttons beside the map while no drive is on: one below the other,
/// in two or three columns where the sheet leaves little height.
class BrowseButtons extends StatelessWidget {
  final NaviController controller;

  /// Turns the map back to the north; null while it is not turned.
  final VoidCallback? onNorth;
  final VoidCallback onMapView;

  const BrowseButtons({super.key, required this.controller, this.onNorth, required this.onMapView});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    // Built up from the bottom right, so that "my location" always stays there,
    // under the thumb, however many columns there are.
    return Align(
      alignment: Alignment.bottomRight,
      child: Wrap(
        direction: Axis.vertical,
        verticalDirection: VerticalDirection.up,
        textDirection: TextDirection.rtl,
        spacing: 10,
        runSpacing: 10,
        children: [
          RoundButton(
            icon: c.follow ? Icons.my_location : Icons.location_searching,
            tooltip: ScreenTexts.myPosition,
            onTap: c.recenter,
            color: c.follow ? routeBlue : null,
          ),
          if (c.dest == null && ParkButton.shown(c)) ParkButton(controller: c),
          RoundButton(
            icon: Icons.help_outline,
            tooltip: Texts.legendOpen,
            onTap: () => showLegend(context, trafficUnavailable: c.traffic.report.hasError, mic: c.mic),
          ),
          RoundButton(icon: Icons.tune, tooltip: Texts.mapViewTooltip, onTap: onMapView),
          if (onNorth != null) RoundButton(icon: Icons.explore, tooltip: ScreenTexts.alignNorth, onTap: onNorth!),
          if (TripReview(c).open > 0) ReviewButton(c),
        ],
      ),
    );
  }
}
