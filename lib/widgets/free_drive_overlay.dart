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
import 'map_menu.dart';
import 'mic_status.dart';
import 'palette.dart';
import 'round_button.dart';
import 'sound_entry.dart';
import 'speed_widgets.dart';
import 'speedometer.dart';
import 'top_corners.dart';
import 'voice_commands_entry.dart';
import 'voice_cue_overlay.dart';

/// Free drive, portrait: where the "© OpenStreetMap" notice stands, right,
/// 8 dp above the speedometer. The limit sign sits above it.
double freeDriveNoticeBottom(Size size, EdgeInsets pad) =>
    16 + pad.bottom + actionBarHeight(false, size.height) + 12 + _tachoHeight(size, pad) + 8;

double _tachoHeight(Size size, EdgeInsets pad) => math.min(
    math.min((size.width - 12 - (12 + pad.right) - 88) / 2, 120.0) + 24,
    tachoMaxHeight(size.height, actionBarHeight(false, size.height)));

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
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.explore, color: routeBlue),
              const SizedBox(width: 10),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const Text(FreeDriveTexts.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(FreeDriveTexts.detail, style: TextStyle(fontSize: 14, color: context.softTextColor)),
                ]),
              ),
            ]),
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
  final bool showFine;

  const FreeDriveOverlay({
    super.key,
    required this.controller,
    required this.landscape,
    required this.menu,
    required this.onSearch,
    this.onMapView,
    this.driveHint,
    this.showFine = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pad = MediaQuery.of(context).padding;
    final size = MediaQuery.sizeOf(context);
    final barHeight = actionBarHeight(landscape, size.height);
    final menuButton = MapMenu(state: menu, mirrored: !landscape, entries: [
      micMenuEntry(context, c),
      voiceCommandsMenuEntry(context, c.mic),
      soundMenuEntry(context, c),
      if (onMapView != null)
        MapMenuEntry(
            icon: Icons.tune,
            tooltip: Texts.menuMapView,
            semantics: Texts.mapViewSemantics,
            onTap: onMapView!),
    ]);
    final menuWithMic = Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
        children: [menuButton, MicStatus(mic: c.mic)]);
    final search = RoundButton(
        icon: Icons.search, tooltip: FreeDriveTexts.searchTooltip, onTap: onSearch, diameter: 56);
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
                  onTap: c.free.end,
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
    final actions = DriveActionBar(controller: c, landscape: landscape, voiceMode: c.mic.on);
    final limitSign = MapLimitSign(
      limit: c.limits.shownLimit,
      own: c.limits.own.active,
      lifted: c.limits.showsLiftSign,
      liftId: c.limits.liftId,
      town: c.limits.inTown && c.limits.own.sign == 50,
      pulseId: c.limits.autoTownStartedNow ? c.limits.autoTownId : 0,
      liftLabel: c.limits.autoTownEndedNow ? TownTexts.townEndedAutoSemantics : null,
    );
    final rightPad = 12 + pad.right;
    final rowBottom = 16 + pad.bottom;
    if (landscape) {
      final left = math.min(math.min(320, size.width * 0.55), math.max(size.width * 0.36, 300)) + pad.left;
      return Stack(children: [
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
              child: Column(children: [
                const FreeDriveStrip(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, gap) =>
                        Center(child: speedometer(width: gap.maxWidth, gap: gap.maxHeight)),
                  ),
                ),
                const SizedBox(height: 8),
                actions,
              ]),
            ),
          ),
        ),
        Positioned(left: left + 12, top: pad.top + 8, child: menuWithMic),
        Positioned(right: rightPad, top: pad.top + 8, child: search),
        Positioned(right: rightPad, bottom: rowBottom, child: end(EndButton.size)),
        Positioned(right: rightPad, bottom: rowBottom + EndButton.size + 12, child: limitSign),
        Positioned.fill(child: VoiceCueOverlay(mic: c.mic, leftInset: left)),
      ]);
    }
    return Stack(children: [
      Positioned(
        left: 12,
        bottom: rowBottom + barHeight + 12,
        child: speedometer(portrait: true, width: size.width - 12 - rightPad),
      ),
      Positioned(left: 8, right: 8, bottom: rowBottom, child: actions),
      Positioned(
        right: rightPad,
        bottom: rowBottom + barHeight + 12 + _tachoHeight(size, pad) + 12 + freeDriveNoticeRoom,
        child: limitSign,
      ),
      Positioned(
        top: pad.top + 8,
        left: 10,
        right: 10,
        child: Column(children: [
          const FreeDriveStrip(),
          TopCorners(
            // End first, then the search (Susi).
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              end(EndButton.compactSize),
              const SizedBox(width: 12),
              search,
            ]),
            leadingWidth: EndButton.compactSize + 12 + 56,
            mic: MicStatus(mic: c.mic, mirrored: true),
            menu: menuButton,
          ),
        ]),
      ),
      Positioned.fill(child: VoiceCueOverlay(mic: c.mic)),
    ]);
  }
}
