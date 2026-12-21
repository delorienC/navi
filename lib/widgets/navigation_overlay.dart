import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../traffic_models.dart';
import 'measure_height.dart';
import 'navigation_panels.dart';
import 'palette.dart';
import 'round_button.dart';
import 'speed_widgets.dart';
import 'status_strips.dart';

/// Width of the column with the banner when the screen is wide.
double bannerColumnWidth(double screenWidth) => math.min(320, screenWidth * 0.36);

/// Everything on top of the map while navigating. Wide screens get a column
/// with the banner on the left, so the banner does not eat a third of the height.
class NavigationOverlay extends StatelessWidget {
  final NaviController controller;
  final bool landscape;

  /// Height of the bar at the bottom (portrait), for what floats above it.
  final double panelHeight;
  final ValueChanged<double> onPanelHeight;
  final VoidCallback onOverview;
  final void Function(RouteTrafficEvent report) onTraffic;

  const NavigationOverlay({
    super.key,
    required this.controller,
    required this.landscape,
    required this.panelHeight,
    required this.onPanelHeight,
    required this.onOverview,
    required this.onTraffic,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pad = MediaQuery.of(context).padding;
    final width = MediaQuery.sizeOf(context).width;
    final left = landscape ? bannerColumnWidth(width) : 0.0;
    final float = landscape ? 36 + pad.bottom : panelHeight + 36;
    final route = c.engine!.route;
    final banner = ManeuverBanner(
      nav: c.nav,
      mode: route.mode,
      rerouting: c.rerouting,
      gpsLost: c.gpsLost,
      offline: c.rerouteFailed,
      destinationName: c.dest?.name ?? '',
    );
    final strips = StatusStrips(controller: c, onOpen: onTraffic);
    final bar = NavigationBottomBar(
      nav: c.nav,
      route: route,
      simulating: c.simulating,
      onStop: c.stopNavigation,
      speed: c.limits,
      column: landscape,
    );
    return Stack(children: [
      if (landscape)
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: left,
          child: Material(
            elevation: 8,
            color: Colors.white,
            child: Padding(
              padding: EdgeInsets.fromLTRB(10 + pad.left, pad.top + 8, 10, 0),
              // The bar with the signs and the slider keeps its full size;
              // banner and warnings scroll if the column gets too short.
              child: Column(children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(children: [banner, strips]),
                  ),
                ),
                bar,
              ]),
            ),
          ),
        )
      else ...[
        Positioned(
          top: pad.top + 8,
          left: 10,
          right: 10,
          child: Column(children: [banner, strips]),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: MeasureHeight(onHeight: onPanelHeight, child: bar),
        ),
      ],
      Positioned(
        left: left + 12,
        bottom: float,
        child: SpeedColumn(
          speed: c.speed,
          limit: c.limits.shownLimit,
          over: c.limits.over,
        ),
      ),
      Positioned(
        right: 12,
        bottom: float,
        child: Column(children: [
          RoundButton(
            icon: c.voiceOn ? Icons.volume_up : Icons.volume_off,
            tooltip: c.voiceOn ? 'Ton aus' : 'Ton an',
            onTap: c.toggleVoice,
          ),
          const SizedBox(height: 10),
          RoundButton(icon: Icons.alt_route, tooltip: 'Übersicht', onTap: onOverview),
          const SizedBox(height: 10),
          RoundButton(icon: Icons.flip, tooltip: 'Head-up-Anzeige', onTap: c.openHeadUp),
        ]),
      ),
      if (!c.follow)
        Positioned(
          left: left,
          right: 0,
          bottom: float,
          child: Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: routeBlue),
              onPressed: c.recenter,
              icon: const Icon(Icons.navigation),
              label: const Text('Zentrieren'),
            ),
          ),
        ),
    ]);
  }
}
