import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../services/speed_limit.dart';
import '../texts.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'detour_notice.dart';
import 'drive_action_bar.dart';
import 'drive_hint_badge.dart';
import 'end_button.dart';
import 'map_menu.dart';
import 'measure_height.dart';
import 'mic_status.dart';
import 'navigation_panels.dart';
import 'palette.dart';
import 'sound_entry.dart';
import 'speed_widgets.dart';
import 'speedometer.dart';
import 'status_strips.dart';
import 'voice_commands_entry.dart';
import 'voice_cue_overlay.dart';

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
///
/// Left: banner, speedometer (in the gap) and the action bar. Top left of the
/// map: the menu. Bottom right of the map: the end button.
class NavigationOverlay extends StatelessWidget {
  final NaviController controller;
  final bool landscape;

  /// Height of the bar at the bottom (portrait), for what floats above it.
  final double panelHeight;
  final ValueChanged<double> onPanelHeight;

  /// Told how far down the banners at the top reach (portrait), for the camera.
  final ValueChanged<double>? onTopInset;
  final VoidCallback onOverview;
  final void Function(RouteTrafficEvent report) onTraffic;

  /// The drive hint from the motion sensors, null if none.
  final DriveHint? driveHint;


  /// Opens the map view settings; null hides the button.
  final VoidCallback? onMapView;

  /// Show what being too fast would cost, in the LED display.
  final bool showFine;

  /// Open or closed state of the menu top left.
  final AutoClose menu;

  const NavigationOverlay({
    super.key,
    required this.controller,
    required this.landscape,
    required this.panelHeight,
    required this.onPanelHeight,
    this.onTopInset,
    required this.onOverview,
    required this.onTraffic,
    required this.menu,
    this.driveHint,
    this.onMapView,
    this.showFine = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pad = MediaQuery.of(context).padding;
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final barHeight = actionBarHeight(landscape, height);
    final left = landscape ? bannerColumnWidth(width, pad.left) : 0.0;
    // Portrait: above the notice at the bottom; landscape: Susi's 16 dp.
    final rowBottom = landscape ? 16 + pad.bottom : panelHeight + 36;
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
    final menuButton = MapMenu(state: menu, entries: [
      if (c.canSwitchNotes)
        MapMenuEntry(
          icon: c.sendingNotes ? Icons.cloud_upload : Icons.cloud_off,
          tooltip: Texts.sendNotesSwitchTitle,
          note: Texts.sendNotesSwitchNote,
          semantics: Texts.sendNotesSwitchSemantics(c.sendingNotes),
          on: c.sendingNotes,
          keepOpen: true,
          onTap: () {
            final on = !c.sendingNotes;
            c.setSendingNotes(on);
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                  content: Text(on ? Texts.sendNotesOnToast : Texts.sendNotesOffToast),
                  duration: const Duration(seconds: 2)));
          },
        ),
      micMenuEntry(context, c),
      voiceCommandsMenuEntry(context, c.mic),
      soundMenuEntry(context, c),
      MapMenuEntry(icon: Icons.alt_route, tooltip: 'Übersicht', onTap: onOverview),
      MapMenuEntry(icon: Icons.flip, tooltip: Texts.menuHeadUp,
          semantics: Texts.menuHeadUpSemantics,
          onTap: c.openHeadUp),
      if (onMapView != null)
        MapMenuEntry(
            icon: Icons.tune,
            tooltip: Texts.menuMapView,
            semantics: Texts.mapViewSemantics,
            onTap: onMapView!),
    ]);
    final menuWithMic = Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
        children: [menuButton, MicStatus(mic: c.mic)]);
    Widget speedometer({bool portrait = false, double width = 330, double gap = 200}) => Speedometer(
          speed: c.speed,
          limit: c.limits.shownLimit,
          over: c.limits.over,
          hint: driveHint,
          portrait: portrait,
          maxHeight: tachoMaxHeight(height, barHeight),
          width: width,
          gap: gap,
          showFine: showFine,
        );
    final bar = NavigationBottomBar(
      nav: c.nav,
      route: route,
      simulating: c.simulating,
      column: landscape,
    );
    final actions = DriveActionBar(controller: c, landscape: landscape, voiceMode: c.mic.on);
    // Right of the map, above the end button: the limit sign, then "Zentrieren".
    final rightStack = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      if (!c.follow) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: routeBlue,
              minimumSize: const Size(0, 56)),
          onPressed: c.recenter,
          icon: const Icon(Icons.navigation),
          label: const Text('Zentrieren'),
        ),
        const SizedBox(height: 12),
      ],
      MapLimitSign(
        limit: c.limits.shownLimit,
        lifted: c.limits.showsLiftSign,
        liftId: c.limits.liftId,
        town: c.limits.inTown && c.limits.own.sign == 50,
        blinking: c.limits.own.blinking,
        keepLabel: _keepLabel(c),
        onKeep: () {
          final sign = c.limits.own.sign;
          if (sign != null) c.limits.tapSign(sign);
        },
      ),
    ]);
    final rightPad = 12 + pad.right;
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
              // Banner on top, the speedometer in the gap, below it the
              // arrival line and the action bar, which are fixed.
              child: Column(children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, box) => Column(children: [
                      banner(box.maxHeight),
                      Expanded(
                        child: LayoutBuilder(builder: (_, gap) {
                          return Center(
                            child: speedometer(width: gap.maxWidth, gap: gap.maxHeight),
                          );
                        }),
                      ),
                    ]),
                  ),
                ),
                bar,
                const SizedBox(height: 8),
                actions,
              ]),
            ),
          ),
        ),
      if (landscape)
        Positioned(
          left: left + 12,
          top: pad.top + 8,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            menuWithMic,
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: (width - left) * 0.6 - MapMenu.size - 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                StatusStrips(controller: c, onOpen: onTraffic, capsule: true),
                DetourNotice(controller: c),
              ]),
            ),
          ]),
        ),
      if (!landscape) ...[
        Positioned(
          left: 12,
          bottom: rowBottom + barHeight + 12,
          child: speedometer(portrait: true, width: width - 12 - rightPad),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: rowBottom,
          child: actions,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: MeasureHeight(onHeight: onPanelHeight, child: bar),
        ),
        // Above the LED display (digits up to 120 dp plus 24 dp frame).
        Positioned(
            right: rightPad,
            bottom: rowBottom + barHeight + 12 + math.min((width - 12 - rightPad - 88) / 2, 120.0) + 24 + 12,
            child: rightStack),
        // Last: the open menu lies over the LED display and the buttons.
        Positioned(
          top: pad.top + 8,
          left: 10,
          right: 10,
          child: MeasureHeight(
            onHeight: (h) => onTopInset?.call(pad.top + 8 + h),
            child: Column(children: [
              banner(),
              StatusStrips(controller: c, onOpen: onTraffic),
              DetourNotice(controller: c),
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 2),
                child: Stack(children: [
                  // Beside the menu button; the open menu lies over it (Susi).
                  Positioned(
                      right: 0,
                      top: 0,
                      child: EndButton(onEnd: c.stopNavigation, diameter: EndButton.compactSize)),
                  Align(alignment: Alignment.centerLeft, child: menuWithMic),
                ]),
              ),
            ]),
          ),
        ),
      ],
      if (landscape) ...[
        Positioned(right: rightPad, bottom: rowBottom, child: EndButton(onEnd: c.stopNavigation)),
        Positioned(right: rightPad, bottom: rowBottom + EndButton.size + 12, child: rightStack),
      ],
      // Last: the sign of an understood voice command lies over everything.
      Positioned.fill(child: VoiceCueOverlay(mic: c.mic, leftInset: landscape ? left : 0)),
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
