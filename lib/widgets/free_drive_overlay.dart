import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/navi_controller.dart';
import '../logic/speed_watch.dart';
import '../texts.dart';
import '../texts_free.dart';
import '../texts_town.dart';
import 'app_theme.dart';
import 'drive_action_bar.dart';
import 'drive_hint_badge.dart';
import 'end_button.dart';
import 'game_menu_entry.dart';
import 'review_menu_entry.dart';
import 'hidden_under_menu.dart';
import 'map_corner.dart';
import 'map_menu.dart';
import 'measure_height.dart';
import 'mic_banner.dart';
import 'mic_status.dart';
import 'navigation_panels.dart';
import 'palette.dart';
import 'parking_list.dart';
import 'round_button.dart';
import 'sign_column.dart';
import 'sound_entry.dart';
import 'speed_widgets.dart';
import 'speedometer.dart';
import 'status_strips.dart';
import 'top_corners.dart';
import 'test_log_entry.dart';
import 'voice_commands_entry.dart';
import 'voice_cue_overlay.dart';
import 'road_data_page.dart';

/// Free drive, portrait: where the "© OpenStreetMap" notice stands, left,
/// 8 dp above the speedometer. The limit sign sits above it.
double freeDriveNoticeBottom(Size size, EdgeInsets pad) {
  final bar = actionBarHeight(false, size.height);
  return 16 + pad.bottom + bar + 12 + portraitTachoHeight(size, pad, bar) + 8;
}

/// Room of the notice above the speedometer (its height), for what stands above.
const freeDriveNoticeRoom = 24.0;

/// The narrow strip "Freie Fahrt / ohne Ziel" in the place of the banner.
class FreeDriveStrip extends StatelessWidget {
  const FreeDriveStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: FreeDriveTexts.semantics,
      excludeSemantics: true,
      child: Material(
        color: context.panelColor,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.isDark ? darkRaised : Colors.black12),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.explore, color: routeBlue),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(FreeDriveTexts.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(FreeDriveTexts.detail, style: TextStyle(fontSize: 14, color: context.softTextColor)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything on top of the map in a free drive: the drive view of the
/// navigation without banner and arrival bar. Strip on top, search and end
/// button beside it, speedometer, limit sign and the four buttons as usual.
class FreeDriveOverlay extends StatelessWidget {
  final NaviController controller;
  final bool landscape;
  final AutoClose menu;
  final VoidCallback onSearch;
  final VoidCallback? onMapView;
  final DriveHint? driveHint;

  /// The buttons for direction and centring on the map.
  final CornerBuilder corner;

  /// Told how much of the screen the things at the top cover.
  final ValueChanged<double>? onTopInset;
  final bool showFine;

  const FreeDriveOverlay({
    super.key,
    required this.controller,
    required this.landscape,
    required this.menu,
    required this.onSearch,
    this.onMapView,
    this.driveHint,
    this.corner = noCorner,
    this.onTopInset,
    this.showFine = true,
  });

  @override
  Widget build(BuildContext context) => TopInsetBuilder(builder: _build);

  Widget _build(BuildContext context, double topInset, ValueChanged<double> reportTop) {
    final c = controller;
    final scaler = MediaQuery.textScalerOf(context);
    final pad = MediaQuery.of(context).padding;
    final size = MediaQuery.sizeOf(context);
    final barHeight = actionBarHeight(landscape, size.height);
    // The open menu ends above the speedometer, in landscape above the end
    // button and the map notice.
    final menuRoom = landscape
        ? size.height - pad.vertical - 8 - MapMenu.size - 16 - EndButton.size - 8
        : math.max(
            2 * MapMenu.size,
            size.height - topInset - (16 + pad.bottom + barHeight + 12 + portraitTachoHeight(size, pad, barHeight) + 8),
          );
    final menuButton = MapMenu(
      state: menu,
      mirrored: true,
      maxHeight: menuRoom,
      entries: [
        micMenuEntry(context, c),
        gameMenuEntry(c),
        ...reviewMenuEntries(c),
        voiceCommandsMenuEntry(context, c.mic),
        ...testLogMenuEntries(context),
        soundMenuEntry(context, c),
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
    final search = RoundButton(
      icon: Icons.search,
      tooltip: FreeDriveTexts.searchTooltip,
      onTap: onSearch,
      diameter: 56,
    );
    final looking = c.parkWays.roaming && c.navigating;
    Widget end(double d) => Semantics(
      label: FreeDriveTexts.endTooltip,
      button: true,
      child: Tooltip(
        message: FreeDriveTexts.endTooltip,
        child: SizedBox(
          width: d,
          height: d,
          child: Material(
            elevation: 4,
            shape: const CircleBorder(),
            color: hazardRed,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: looking ? c.stopNavigation : c.free.end,
              child: const Icon(Icons.close, color: Colors.white, size: 26),
            ),
          ),
        ),
      ),
    );
    Widget speedometer({bool portrait = false, double width = 330, double gap = 200}) => Speedometer(
      speed: c.speed,
      limit: c.limits.shownLimit,
      over: c.limits.over,
      hint: driveHint,
      portrait: portrait,
      maxHeight: tachoMaxHeight(size.height, barHeight),
      width: width,
      gap: gap,
      showFine: showFine,
    );
    // While looking for a place to park the way there takes the place of the strip.
    Widget strip([double? maxHeight]) => looking
        ? ManeuverBanner(
            maxHeight: maxHeight,
            nav: c.nav,
            mode: c.engine!.route.mode,
            rerouting: c.rerouting,
            gpsLost: c.gpsLost,
            offline: false,
            destinationName: '',
            parking: c.parkWays.followed?.place.kind,
            away: c.nav?.remainingDistance,
          )
        : const FreeDriveStrip();
    final park = ParkButton.shown(c) ? ParkButton(controller: c) : null;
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
    final rightPad = 12 + pad.right;
    final rowBottom = 16 + pad.bottom;
    // The signs stand under the limit, above [bottom] and under [top].
    SignColumn signColumn(double top, double bottom, int max) => SignColumn(
      controller: c,
      limit: limitSign,
      size: signSize,
      slots: signSlots(
        size.height - top - bottom,
        scaler,
        signSize,
        max,
        twoBoards: c.limits.shownWindow != null && c.limits.limitLeft != null,
      ),
    );
    final columnBottom = freeDriveNoticeBottom(size, pad) + freeDriveNoticeRoom + 4;
    final roomBelow = size.height - topInset - columnBottom;
    final places = rowSlots(roomBelow), tight = roomBelow < roomForMessages;
    // No room for it under the buttons at the top: in the place of the search,
    // never over the car.
    final squeezed = park != null && roomBelow < ParkButton.size;
    if (landscape) {
      final column = signColumn(pad.top + 8, pad.bottom + 32, maxSlotsLandscape);
      final left = math.min(math.min(320, size.width * 0.55), math.max(size.width * 0.36, 300)) + pad.left;
      return Stack(
        children: [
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
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) => Column(
                          children: [
                            strip(box.maxHeight),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (_, gap) => Center(
                                  child: speedometer(width: gap.maxWidth, gap: gap.maxHeight),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    actions,
                  ],
                ),
              ),
            ),
          ),
          // Under what stands at the top right: nothing there may be covered.
          Positioned(
            left: left + 12 + 72 + 8,
            right: 0,
            top: 0,
            bottom: 0,
            child: CornerAboveEnd(
              menu: menu,
              corner: corner,
              topInset: topInset,
              mapWidth: size.width - left,
              right: rightPad,
              bottom: rowBottom,
              park: park,
            ),
          ),
          Positioned(
            left: left + 12 + 72 + 8,
            right: 8 + pad.right,
            top: pad.top + 8,
            child: TopRight(
              onHeight: (h) => reportTop(pad.top + 8 + h),
              messages: c.mic,
              leading: search,
              mic: MicStatus(mic: c.mic, mirrored: true, beside: const TestLogPill()),
              menu: menuButton,
              // Hints ahead as a small pill, as in the navigation.
              below: [
                StatusStrips(controller: c, onOpen: (_) {}, capsule: true, listSlots: column.slots),
                MicPills(mic: c.mic, align: CrossAxisAlignment.end),
              ],
            ),
          ),
          Positioned(right: rightPad, bottom: rowBottom, child: end(EndButton.size)),
          Positioned(left: left + 12, top: pad.top + 8, child: column),
          Positioned.fill(
            child: VoiceCueOverlay(mic: c.mic, leftInset: left),
          ),
        ],
      );
    }
    return Stack(
      children: [
        Positioned(
          left: 12,
          bottom: rowBottom + barHeight + 12,
          child: speedometer(portrait: true, width: size.width - 12 - rightPad),
        ),
        Positioned(left: 8, right: 8, bottom: rowBottom, child: actions),
        if (park != null && !squeezed) Positioned(left: 12, bottom: columnBottom, child: park),
        Positioned(
          left: 12,
          // Not even room for one below the menu: left of that.
          right: rightPad + (roomBelow < MapCorner.one ? MapMenu.size + 4 : 0),
          bottom: freeDriveNoticeBottom(size, pad),
          child: Align(
            alignment: Alignment.bottomRight,
            child: HiddenUnderMenu(
              menu: menu,
              child: corner(narrow: roomBelow < MapCorner.both, noticeBeside: true),
            ),
          ),
        ),
        Positioned(
          top: pad.top + 8,
          left: 10,
          right: 10,
          child: Column(
            children: [
              MeasureHeight(
                // Strip and the row of buttons under it.
                onHeight: (h) {
                  reportTop(pad.top + 8 + h + 8 + MapMenu.size);
                  onTopInset?.call(pad.top + 8 + h + 8 + MapMenu.size);
                },
                child: Column(
                  children: [
                    // What was understood takes the place of the strip for a moment.
                    Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        FadesUnderMicBanner(mic: c.mic, child: strip()),
                        MicBanner(mic: c.mic),
                      ],
                    ),
                    StatusStrips(controller: c, onOpen: (_) {}, listSlots: places),
                  ],
                ),
              ),
              TopCorners(
                // End first, then the search.
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [end(EndButton.compactSize), const SizedBox(width: 12), squeezed ? park : search],
                ),
                leadingWidth: EndButton.compactSize + 12 + 56,
                mic: MicStatus(mic: c.mic, mirrored: true, beside: const TestLogPill()),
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
        Positioned.fill(child: VoiceCueOverlay(mic: c.mic)),
      ],
    );
  }
}
