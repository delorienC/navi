import 'package:material_ui/material_ui.dart';

import 'osm_attribution.dart';

/// Widest the notice gets (with the traffic source).
const _noticeWidth = 190.0;

/// Where the "© OpenStreetMap" notice stands: last child of the map screen's
/// stack, so nothing can cover it. It sits just above the lowest panel
/// ([panelHeight], null without one); what floats above the panel keeps clear
/// of it. While navigating on a wide screen the end button is at the bottom
/// right, so the notice keeps to the room beside it (Susi): in the middle when
/// there is enough, else at the left, and smaller if it must.
class PlacedNotice extends StatelessWidget {
  final double column;
  final bool landscape;
  final bool navigating;
  final double? panelHeight;
  final bool withTraffic;

  /// Free drive, portrait: the notice sits right, [freeBottom] dp from the
  /// bottom (8 dp above the speedometer).
  final double? freeBottom;

  const PlacedNotice({
    super.key,
    required this.column,
    required this.landscape,
    required this.navigating,
    required this.panelHeight,
    required this.withTraffic,
    this.freeBottom,
  });

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    final notice = OsmAttribution(withTraffic: withTraffic);
    final free = freeBottom;
    if (free != null && !landscape) {
      return Positioned(
          right: 12 + MediaQuery.paddingOf(context).right, bottom: free, child: notice);
    }
    if (landscape && navigating) {
      final endSide = 12 + MediaQuery.paddingOf(context).right + 64 + 8;
      final room = (MediaQuery.sizeOf(context).width - column - _noticeWidth) / 2;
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
      bottom: (panelHeight ?? inset) + 6,
      child: notice,
    );
  }
}
