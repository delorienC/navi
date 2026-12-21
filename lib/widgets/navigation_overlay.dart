import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../services/speed_limit.dart';
import '../texts.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'drive_hint_badge.dart';
import 'measure_height.dart';
import 'navigation_panels.dart';
import 'palette.dart';
import 'round_button.dart';
import 'speed_widgets.dart';
import 'status_strips.dart';

/// Width of the column with the banner when the screen is wide.
///
/// Five signs of 56 dp need 300 dp, so a narrow screen gets a wider column
/// than 36 percent, but never more than 55 percent of the width.
/// [padLeft] is the notch or rounded corner on the left, which the column
/// has to make room for as well.
double bannerColumnWidth(double screenWidth, [double padLeft = 0]) =>
    math.min(math.min(320, screenWidth * 0.55), math.max(screenWidth * 0.36, 300)) + padLeft;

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

  /// The drive hint from the motion sensors, null if none.
  final DriveHint? driveHint;

  /// Opens the map view settings; null hides the button.
  final VoidCallback? onMapView;

  const NavigationOverlay({
    super.key,
    required this.controller,
    required this.landscape,
    required this.panelHeight,
    required this.onPanelHeight,
    required this.onOverview,
    required this.onTraffic,
    this.driveHint,
    this.onMapView,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pad = MediaQuery.of(context).padding;
    final width = MediaQuery.sizeOf(context).width;
    final left = landscape ? bannerColumnWidth(width, pad.left) : 0.0;
    final float = landscape ? 36 + pad.bottom : panelHeight + 36;
    final route = c.engine!.route;
    ManeuverBanner banner([double? maxHeight]) => ManeuverBanner(
      maxHeight: maxHeight,
      nav: c.nav,
      mode: route.mode,
      rerouting: c.rerouting,
      gpsLost: c.gpsLost,
      offline: c.rerouteFailed,
      destinationName: c.dest?.name ?? '',
    );
    final strips = StatusStrips(controller: c, onOpen: onTraffic);
    // The drive hint stands where the other messages are: in the left column
    // (landscape) or under the banner (portrait).
    Widget hint({bool fit = false}) {
      final h = driveHint;
      final badge = AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        child: h == null
            ? const SizedBox.shrink()
            : DriveHintBadge(key: ValueKey(h), hint: h),
      );
      if (!fit) return Padding(padding: const EdgeInsets.only(top: 8), child: badge);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: badge)),
      );
    }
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
            color: context.panelColor,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  10 + pad.left, pad.top + 8, 10, math.max(8, pad.bottom)),
              // Banner takes what is left; bar with signs and slider is fixed.
              child: Column(children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, box) => Column(children: [
                      banner(box.maxHeight),
                      // The drive hint takes what the banner leaves (Susi).
                      Expanded(child: hint(fit: true)),
                    ]),
                  ),
                ),
                const SizedBox(height: 4),
                bar,
              ]),
            ),
          ),
        ),
      if (landscape)
        Positioned(
          left: left + 12,
          top: pad.top + 8,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: (width - left) * 0.6),
            child: StatusStrips(controller: c, onOpen: onTraffic, capsule: true),
          ),
        ),
      if (!landscape) ...[
        Positioned(
          top: pad.top + 8,
          left: 10,
          right: 10,
          child: Column(children: [banner(), strips, hint()]),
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
          blinking: c.limits.own.blinking,
          keepLabel: _keepLabel(c),
          onKeep: () {
            final sign = c.limits.own.sign;
            if (sign != null) c.limits.tapSign(sign);
          },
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
          if (onMapView != null) ...[
            const SizedBox(height: 10),
            Semantics(
              label: Texts.mapViewSemantics,
              child: RoundButton(icon: Icons.tune, tooltip: Texts.mapViewTooltip, onTap: onMapView!),
            ),
          ],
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

/// What a screen reader says for the blinking sign on the map: the same as for
/// the blinking sign in the row.
String? _keepLabel(NaviController c) {
  final own = c.limits.own;
  final sign = own.sign;
  if (!own.blinking || sign == null) return null;
  final osm = c.limits.osm;
  final osmText = osm.kind == SpeedLimitKind.value ? '${osm.kmh}' : Texts.signNoLimit;
  return sign == liftSign ? Texts.signLiftBlinking(osmText) : Texts.signBlinking(sign, osmText);
}
