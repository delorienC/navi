import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/arrow_anchor.dart';
import '../logic/navi_controller.dart';
import 'app_theme.dart';
import 'browse_buttons.dart';
import 'destination_sheet.dart';
import 'measure_height.dart';
import 'search_panel.dart';

/// What lies on the map while no drive runs: search, buttons and the sheet of the destination.
class BrowseLayer extends StatelessWidget {
  final NaviController controller;

  /// The sheet stands at the left (landscape) instead of at the bottom.
  final bool sideSheet;

  /// Height of the sheet at the bottom, as last measured.
  final double panelHeight;
  final ValueChanged<double> onPanelHeight;
  final TextEditingController searchText;
  final FocusNode searchFocus;

  /// Null while north is up: no button to turn the map then.
  final VoidCallback? onNorth;
  final VoidCallback onMapView;
  final void Function(LatLng point) onShowStep;

  const BrowseLayer({
    super.key,
    required this.controller,
    required this.sideSheet,
    required this.panelHeight,
    required this.onPanelHeight,
    required this.searchText,
    required this.searchFocus,
    required this.onNorth,
    required this.onMapView,
    required this.onShowStep,
  });

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final hasSheet = controller.dest != null && !sideSheet;
    final left = sideSheet ? sheetColumn + pad.left : 0.0;
    final float = hasSheet ? panelHeight + 36 : 32 + pad.bottom;
    final sheet = DestinationSheet(
      controller: controller,
      onSaved: (m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))),
      onShowStep: onShowStep,
    );
    return Stack(
      children: [
        Positioned(
          top: pad.top + 10,
          left: left + 12,
          right: 12,
          bottom: MediaQuery.viewInsetsOf(context).bottom,
          child: Align(
            alignment: Alignment.topCenter,
            child: SearchArea(controller: controller, text: searchText, focus: searchFocus),
          ),
        ),
        if (!SearchArea.listOpen(controller, searchFocus))
          Positioned(
            top: pad.top + 66,
            right: 12,
            bottom: float, // below the search field
            child: BrowseButtons(controller: controller, onNorth: onNorth, onMapView: onMapView),
          ),
        if (sideSheet)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: left,
            child: Material(
              elevation: 8,
              color: context.panelColor,
              child: SafeArea(right: false, bottom: false, child: sheet), // the sheet keeps the bottom free itself
            ),
          )
        else if (hasSheet)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MeasureHeight(onHeight: onPanelHeight, child: sheet),
          ),
      ],
    );
  }
}
