import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/navi_controller.dart';
import '../logic/speed_watch.dart';
import '../texts.dart';
import '../texts_screen.dart';
import '../texts_town.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'detour_notice.dart';
import 'drive_action_bar.dart';
import 'drive_hint_badge.dart';
import 'end_button.dart';
import 'game_menu_entry.dart';
import 'review_menu_entry.dart';
import 'hidden_under_menu.dart';
import 'map_corner.dart';
import 'map_menu.dart';
import 'measure_height.dart';
import 'mic_status.dart';
import 'navigation_panels.dart';
import 'parking_list.dart';
import 'sign_column.dart';
import 'sound_entry.dart';
import 'speed_widgets.dart';
import 'speedometer.dart';
import 'status_strips.dart';
import 'top_corners.dart';
import 'test_log_entry.dart';
import 'camera_badges.dart';
import 'voice_commands_entry.dart';
import 'voice_cue_overlay.dart';
import 'road_data_page.dart';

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
/// Landscape: a column with banner, speedometer and the action bar, the menu
/// top left of the map and the end button bottom right. Portrait: the end
/// button top left and the menu top right, under the banner.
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

  /// The buttons for direction and centring on the map.
  final CornerBuilder corner;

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
    this.corner = noCorner,
    this.driveHint,
    this.onMapView,
    this.showFine = true,
  });

  @override
  Widget build(BuildContext context) => TopInsetBuilder(builder: _build);

  Widget _build(BuildContext context, double topInset, ValueChanged<double> reportTop) {
    final c = controller;
    final scaler = MediaQuery.textScalerOf(context);
    final pad = MediaQuery.of(context).padding;
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final barHeight = actionBarHeight(landscape, height);
    final left = landscape ? bannerColumnWidth(width, pad.left) : 0.0;
    // Portrait: above the notice at the bottom; landscape: 16 dp.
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
      parking: c.parkWays.followed?.place.kind,
    );
    // Portrait: 8 dp above the speedometer.
    final columnBottom =
        rowBottom + barHeight + 12 + portraitTachoHeight(MediaQuery.sizeOf(context), pad, barHeight) + 8;
    final roomBelow = height - topInset - columnBottom;
    final places = rowSlots(roomBelow), tight = roomBelow < roomForMessages;
    // Portrait: the open menu ends above the speedometer.
    // In landscape the menu ends above the end button and the map notice.
    final menuRoom = math.max(
      2 * MapMenu.size,
      landscape
          ? height - pad.top - 8 - MapMenu.size - rowBottom - EndButton.size - 8
          : height - topInset - columnBottom,
    );
    final menuButton = MapMenu(
      state: menu,
      mirrored: true,
      maxHeight: menuRoom,
      entries: [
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
                ..showSnackBar(
                  SnackBar(
                    content: Text(on ? Texts.sendNotesOnToast : Texts.sendNotesOffToast),
                    duration: const Duration(seconds: 2),
                  ),
                );
            },
          ),
        micMenuEntry(context, c),
        gameMenuEntry(c),
        ...reviewMenuEntries(c),
        voiceCommandsMenuEntry(context, c.mic),
        ...testLogMenuEntries(context),
        soundMenuEntry(context, c),
        MapMenuEntry(icon: Icons.alt_route, tooltip: ScreenTexts.overview, onTap: onOverview),
        MapMenuEntry(
          icon: Icons.flip,
          tooltip: Texts.menuHeadUp,
          semantics: Texts.menuHeadUpSemantics,
          onTap: c.openHeadUp,
        ),
        if (onMapView != null)
          MapMenuEntry(
            icon: Icons.tune,
            tooltip: Texts.menuMapView,
            semantics: Texts.mapViewSemantics,
            onTap: onMapView!,
          ),
        ...roadDataMenuEntries(context),
      ],
    );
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
    final bar = NavigationBottomBar(nav: c.nav, route: route, simulating: c.simulating, column: landscape);
    final actions = DriveActionBar(controller: c, landscape: landscape, voiceMode: c.mic.on);
    final signSize = listSignSizeFor(MediaQuery.sizeOf(context), pad, scaler);
    final limitSign = MapLimitSign(
      size: signSize,
      limit: c.limits.shownLimit,
      own: c.limits.own.active,
      lifted: c.limits.showsLiftSign,
      liftId: c.limits.liftId,
      window: c.limits.shownWindow,
      left: c.limits.limitLeft,
      town: c.limits.inTown && c.limits.own.sign == 50,
      pulseId: c.limits.autoTownStartedNow ? c.limits.autoTownId : 0,
      liftLabel: c.limits.autoTownEndedNow ? TownTexts.townEndedAutoSemantics : null,
    );
    // The signs stand under the limit, above [bottom] and under [top].
    SignColumn signColumn(double top, double bottom, int max) => SignColumn(
      controller: c,
      limit: limitSign,
      size: signSize,
      slots: signSlots(
        height - top - bottom,
        scaler,
        signSize,
        max,
        twoBoards: c.limits.shownWindow != null && c.limits.limitLeft != null,
      ),
    );
    final rightPad = 12 + pad.right;
    final column = signColumn(pad.top + 8, pad.bottom + 32, maxSlotsLandscape); // landscape
    return Stack(
      children: [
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
                padding: EdgeInsets.fromLTRB(10 + pad.left, pad.top + 8, 10, math.max(8, pad.bottom)),
                // Banner on top, the speedometer in the gap, below it the
                // arrival line and the action bar, which are fixed.
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) => Column(
                          children: [
                            banner(box.maxHeight),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (_, gap) {
                                  return Center(
                                    child: speedometer(width: gap.maxWidth, gap: gap.maxHeight),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    bar,
                    const SizedBox(height: 8),
                    actions,
                  ],
                ),
              ),
            ),
          ),
        // Under what stands at the top right: nothing there may be covered.
        if (landscape)
          Positioned(
            left: left + 12 + 72 + 8,
            right: 0,
            top: 0,
            bottom: 0,
            child: CornerAboveEnd(
              menu: menu,
              corner: corner,
              topInset: topInset,
              mapWidth: width - left,
              right: rightPad,
              bottom: rowBottom,
              park: ParkButton.shown(c) ? ParkButton(controller: c) : null,
            ),
          ),
        if (landscape)
          Positioned(
            left: left + 12 + 72 + 8,
            right: 8 + pad.right,
            top: pad.top + 8,
            child: TopRight(
              onHeight: (h) => reportTop(pad.top + 8 + h),
              messages: c.mic,
              mic: MicStatus(mic: c.mic, mirrored: true, beside: const DriveBadges()),
              menu: menuButton,
              below: [
                StatusStrips(controller: c, onOpen: onTraffic, capsule: true, listSlots: column.slots),
                DetourNotice(controller: c),
                MicPills(mic: c.mic, align: CrossAxisAlignment.end),
              ],
            ),
          ),
        if (!landscape) ...[
          Positioned(
            left: 12,
            bottom: rowBottom + barHeight + 12,
            child: speedometer(portrait: true, width: width - 12 - rightPad),
          ),
          Positioned(left: 8, right: 8, bottom: rowBottom, child: actions),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MeasureHeight(onHeight: onPanelHeight, child: bar),
          ),
          Positioned(
            // Not even room for one below the menu: between that and the end button.
            left: roomBelow < MapCorner.one ? 12 + EndButton.compactSize + 8 : 12,
            right: rightPad + (roomBelow < MapCorner.one ? MapMenu.size + 4 : 0),
            bottom: columnBottom,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (ParkButton.shown(c)) ParkButton(controller: c),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: HiddenUnderMenu(
                      menu: menu,
                      child: corner(narrow: roomBelow < MapCorner.both),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Last: the open menu lies over the LED display and the buttons.
          Positioned(
            top: pad.top + 8,
            left: 10,
            right: 10,
            child: MeasureHeight(
              onHeight: (h) => onTopInset?.call(pad.top + 8 + h),
              child: Column(
                children: [
                  MeasureHeight(
                    // Banner, strips and the row of the menu under them.
                    onHeight: (h) => reportTop(pad.top + 8 + h + 8 + MapMenu.size),
                    child: Column(
                      children: [
                        banner(),
                        StatusStrips(controller: c, onOpen: onTraffic, listSlots: places),
                        DetourNotice(controller: c),
                      ],
                    ),
                  ),
                  TopCorners(
                    messages: c.mic,
                    leading: EndButton(onEnd: c.stopNavigation, diameter: EndButton.compactSize),
                    leadingWidth: EndButton.compactSize,
                    mic: MicStatus(mic: c.mic, mirrored: true, beside: const DriveBadges()),
                    pills: MicPills(mic: c.mic, align: CrossAxisAlignment.end),
                    menu: menuButton,
                    tight: tight,
                    signs: HiddenUnderMenu(
                      menu: menu,
                      child: SignColumn(
                        controller: c,
                        limit: limitSign,
                        size: signSize,
                        slots: places,
                        tight: tight,
                        row: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (landscape) ...[
          Positioned(
            right: rightPad,
            bottom: rowBottom,
            child: EndButton(onEnd: c.stopNavigation),
          ),
          Positioned(left: left + 12, top: pad.top + 8, child: column),
        ],
        landscape
            ? CameraCard(left: left + 12, right: rightPad + EndButton.size + 8, bottom: 4 + pad.bottom + 48 + 4)
            : CameraCard(left: 12, right: 12, bottom: columnBottom),
        // Last: the sign of an understood voice command lies over everything.
        Positioned.fill(
          child: VoiceCueOverlay(mic: c.mic, leftInset: landscape ? left : 0),
        ),
      ],
    );
  }
}
