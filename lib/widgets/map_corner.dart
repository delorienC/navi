import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/map_view.dart';
import '../texts.dart';
import '../texts_screen.dart';
import 'app_theme.dart';
import 'end_button.dart';
import 'hidden_under_menu.dart';
import 'palette.dart';
import 'round_button.dart';

/// Builds the buttons where the layout puts them.
typedef CornerBuilder = Widget Function({bool narrow, bool noticeBeside});
Widget noCorner({bool narrow = false, bool noticeBeside = false}) => const SizedBox.shrink();

/// The buttons for the map while driving: which way is up (always there, one
/// tap changes it) and above it "Zentrieren" once the map was moved by hand, at
/// the right edge, where neither covers the way ahead. After a change the new
/// state stands beside the button for two seconds.
class MapCorner extends StatefulWidget {
  final MapOrientation orientation;
  final ValueChanged<MapOrientation> onOrientation;
  final bool follow;
  final VoidCallback onRecenter;

  /// Little room: side by side, the direction outside.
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
    final centre = RoundButton(
      icon: Icons.my_location,
      tooltip: ScreenTexts.centre,
      onTap: widget.onRecenter,
      color: routeBlue,
      diameter: 48,
    );
    final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!widget.follow && !widget.narrow) ...[centre, const SizedBox(height: 12)],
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
              centre,
              const SizedBox(width: 12),
            ],
            direction,
          ],
        ),
      ],
    );
  }
}

/// Landscape: the buttons for the map stand above the end button, on its axis;
/// what is offered at the end of the drive ([park]) stands left of that button.
class CornerAboveEnd extends StatelessWidget {
  final AutoClose menu;
  final CornerBuilder corner;
  final Widget? park;

  /// How far down the things at the top right reach.
  final double topInset;

  final double mapWidth;

  /// Where the end button stands.
  final double right, bottom;

  const CornerAboveEnd({
    super.key,
    required this.menu,
    required this.corner,
    this.park,
    required this.topInset,
    required this.mapWidth,
    required this.right,
    required this.bottom,
  });

  /// Widest the notice of the map gets (with the traffic source).
  static const noticeWidth = 190.0;

  /// What [park] takes from the notice of the map at the bottom.
  static const parkRoom = 68.0;

  /// Whether the notice ([noticeWidth]) can stay in the middle left of [park];
  /// further left stand the signs.
  static bool noticeFits(double mapWidth, double right) => (mapWidth - noticeWidth) / 2 >= right + 72 + parkRoom;

  @override
  Widget build(BuildContext context) {
    const beside = EndButton.size + 12;
    final park = this.park;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - topInset - bottom - beside;
        // Not even room for one: left of the end button.
        final above = room >= MapCorner.one;
        final buttons = HiddenUnderMenu(
          menu: menu,
          child: corner(narrow: room < MapCorner.both),
        );
        return Stack(
          children: [
            if (above)
              Positioned(
                left: 0,
                right: right + (EndButton.size - 48) / 2,
                bottom: bottom + beside,
                child: Align(alignment: Alignment.bottomRight, child: buttons),
              ),
            Positioned(
              left: 0,
              right: right + beside,
              bottom: bottom,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!above) Flexible(child: buttons),
                  if (!above && park != null) const SizedBox(width: 12),
                  // Else it stands above the notice.
                  if (park != null)
                    Padding(
                      padding: EdgeInsets.only(bottom: noticeFits(mapWidth, right) ? 0 : 16),
                      child: park,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
