import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import 'free_drive_overlay.dart';
import 'map_corner.dart';
import 'osm_attribution.dart';
import 'parking_list.dart';

/// Where the "© OpenStreetMap" notice stands: last child of the map screen's
/// stack, so nothing can cover it. It sits just above the lowest panel; what floats above the panel keeps clear
/// of it. While navigating on a wide screen the end button is at the bottom
/// right, so the notice keeps to the room beside it (Susi): in the middle when
/// there is enough, else at the left, and smaller if it must.
class PlacedNotice extends StatelessWidget {
  final NaviController controller;
  final double column;
  final bool landscape;

  /// Free drive: in portrait the notice stands 8 dp above the speedometer, at
  /// the left; the buttons for the map are at the right.
  final bool free;

  /// Of the panel at the bottom, if there is one.
  final double panelHeight;

  const PlacedNotice({
    super.key,
    required this.controller,
    required this.column,
    required this.landscape,
    required this.free,
    required this.panelHeight,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller, pad = MediaQuery.paddingOf(context);
    final inset = pad.bottom, navigating = c.navigating || free;
    final notice = OsmAttribution(withTraffic: c.traffic.report.events.isNotEmpty);
    if (free && !landscape) {
      return Positioned(left: 12, bottom: freeDriveNoticeBottom(MediaQuery.sizeOf(context), pad), child: notice);
    }
    if (landscape && navigating) {
      final right = 12 + pad.right, map = MediaQuery.sizeOf(context).width - column;
      final besidePark = ParkButton.shown(c) && CornerAboveEnd.noticeFits(map, right);
      final endSide = right + 64 + 8 + (besidePark ? CornerAboveEnd.parkRoom : 0);
      final room = (map - CornerAboveEnd.noticeWidth) / 2;
      final centered = room >= endSide;
      return Positioned(
        left: column + (centered ? endSide : 12),
        right: endSide,
        bottom: 4 + inset,
        child: Align(
          alignment: centered ? Alignment.bottomCenter : Alignment.bottomLeft,
          child: FittedBox(fit: BoxFit.scaleDown, child: notice),
        ),
      );
    }
    return Positioned(
      left: column + 12,
      bottom: (!landscape && (c.navigating || c.dest != null) ? panelHeight : inset) + 6,
      child: notice,
    );
  }
}
