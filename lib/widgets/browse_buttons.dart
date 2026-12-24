import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../texts.dart';
import 'legend_sheet.dart';
import 'palette.dart';
import 'review_menu_entry.dart';
import 'round_button.dart';

/// The round buttons beside the map while no drive is on.
class BrowseButtons extends StatelessWidget {
  final NaviController controller;

  /// Turns the map back to the north; null while it is not turned.
  final VoidCallback? onNorth;
  final VoidCallback onMapView;

  const BrowseButtons({super.key, required this.controller, this.onNorth, required this.onMapView});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(children: [
      ReviewButton(c),
      if (onNorth != null) ...[
        RoundButton(icon: Icons.explore, tooltip: 'Nach Norden ausrichten', onTap: onNorth!),
        const SizedBox(height: 10),
      ],
      RoundButton(icon: Icons.tune, tooltip: Texts.mapViewTooltip, onTap: onMapView),
      const SizedBox(height: 10),
      RoundButton(
        icon: Icons.help_outline,
        tooltip: Texts.legendOpen,
        onTap: () => showLegend(context, trafficUnavailable: c.traffic.report.hasError, mic: c.mic),
      ),
      const SizedBox(height: 10),
      RoundButton(
        icon: c.follow ? Icons.my_location : Icons.location_searching,
        tooltip: 'Mein Standort',
        onTap: c.recenter,
        color: c.follow ? routeBlue : null,
      ),
    ]);
  }
}
