import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/map_view.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'round_button.dart';

/// Builds the buttons where the layout puts them.
typedef CornerBuilder = Widget Function({required bool landscape, bool narrow});
Widget noCorner({required bool landscape, bool narrow = false}) => const SizedBox.shrink();

/// The buttons for the map while driving: which way is up (always there, one
/// tap changes it) and "Zentrieren" once the map was moved by hand. After a
/// change the new state stands beside the button for two seconds (Susi).
class MapCorner extends StatefulWidget {
  final MapOrientation orientation;
  final ValueChanged<MapOrientation> onOrientation;
  final bool follow;
  final VoidCallback onRecenter;

  /// Side by side; in portrait "Zentrieren" stands above the other one at the
  /// right edge, where neither covers the way ahead.
  final bool landscape;

  /// Portrait with little room: side by side as well, the direction outside.
  final bool narrow;

  /// The notice of the map stands left of the buttons (free drive, portrait).
  final bool noticeBeside;

  /// Room (dp) below the menu that both buttons, one above the other, and one take.
  static const both = 116.0, one = 56.0;

  const MapCorner({
    super.key,
    required this.orientation,
    required this.onOrientation,
    required this.follow,
    required this.onRecenter,
    this.landscape = false,
    this.narrow = false,
    this.noticeBeside = false,
  });

  static const showsFor = Duration(seconds: 2);

  @override
  State<MapCorner> createState() => _MapCornerState();
}

class _MapCornerState extends State<MapCorner> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _switch() {
    widget.onOrientation(widget.orientation == MapOrientation.north ? MapOrientation.heading : MapOrientation.north);
    _timer?.cancel();
    setState(() => _timer = Timer(MapCorner.showsFor, () => setState(() => _timer = null)));
  }

  @override
  Widget build(BuildContext context) {
    final north = widget.orientation == MapOrientation.north;
    final direction = RoundButton(
      icon: north ? Icons.explore : Icons.navigation,
      tooltip: north ? Texts.mapNorthSwitch : Texts.mapUpSwitch,
      onTap: _switch,
      diameter: 48,
    );
    final said = _timer == null
        ? null
        : Semantics(
            liveRegion: true,
            child: Material(
              color: context.panelColor,
              elevation: 4,
              shape: const StadiumBorder(),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                // As small as it must be to stand between the buttons.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    north ? Texts.mapOrientationNorthLabel : Texts.mapOrientationUpLabel,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          );
    Widget centre(double diameter) => RoundButton(
      icon: Icons.my_location,
      tooltip: 'Zentrieren',
      onTap: widget.onRecenter,
      color: routeBlue,
      diameter: diameter,
    );
    final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    if (widget.landscape) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          direction,
          const SizedBox(width: 8),
          if (said != null) Flexible(child: said) else if (!widget.follow) centre(56),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!widget.follow && !widget.narrow) ...[centre(48), const SizedBox(height: 12)],
        // Large letters: the text stands above the notice of the map, the button stays.
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (said != null) ...[
              Flexible(
                child: Padding(
                  padding: EdgeInsets.only(bottom: large && widget.noticeBeside ? 40 : 0),
                  child: said,
                ),
              ),
              const SizedBox(width: 8),
            ] else if (!widget.follow && widget.narrow) ...[
              centre(48),
              const SizedBox(width: 12),
            ],
            direction,
          ],
        ),
      ],
    );
  }
}
