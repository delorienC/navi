import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/map_view.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'round_button.dart';

/// The buttons for the map while driving: which way is up (always there, one
/// tap changes it) and "Zentrieren" once the map was moved by hand. After a
/// change the new state stands beside the button for two seconds (Susi).
class MapCorner extends StatefulWidget {
  final MapOrientation orientation;
  final ValueChanged<MapOrientation> onOrientation;
  final bool follow;
  final VoidCallback onRecenter;

  /// Landscape: "Zentrieren" is a round button without text, so it does not
  /// cover the arrow (Susi).
  final bool compact;

  const MapCorner({
    super.key,
    required this.orientation,
    required this.onOrientation,
    required this.follow,
    required this.onRecenter,
    this.compact = false,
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
    widget.onOrientation(
        widget.orientation == MapOrientation.north ? MapOrientation.heading : MapOrientation.north);
    _timer?.cancel();
    setState(() => _timer = Timer(MapCorner.showsFor, () => setState(() => _timer = null)));
  }

  @override
  Widget build(BuildContext context) {
    final north = widget.orientation == MapOrientation.north;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      RoundButton(
        icon: north ? Icons.explore : Icons.navigation,
        tooltip: north ? Texts.mapNorthSwitch : Texts.mapUpSwitch,
        onTap: _switch,
        diameter: 48,
      ),
      const SizedBox(width: 8),
      if (_timer != null)
        Flexible(
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: context.panelColor,
              elevation: 4,
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text(north ? Texts.mapOrientationNorthLabel : Texts.mapOrientationUpLabel,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        )
      else if (!widget.follow && widget.compact)
        RoundButton(
            icon: Icons.my_location, tooltip: 'Zentrieren', onTap: widget.onRecenter, color: routeBlue, diameter: 56)
      else if (!widget.follow)
        Flexible(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: routeBlue, minimumSize: const Size(0, 56)),
            onPressed: widget.onRecenter,
            icon: const Icon(Icons.my_location),
            label: const Text('Zentrieren', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
    ]);
  }
}
