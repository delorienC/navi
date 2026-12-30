import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../logic/test_log.dart';
import '../logic/voice_control.dart';
import 'camera_badges.dart';
import 'map_menu.dart';
import 'measure_height.dart';
import 'mic_banner.dart';

/// The row under the banner in portrait: [leading] at the top left, the menu
/// at the top right and the microphone left of it, below them the signs and
/// under these the messages of the microphone. The open menu lies over all of them.
class TopCorners extends StatelessWidget {
  final Widget leading;

  /// Width [leading] takes, so the microphone never reaches it.
  final double leadingWidth;
  final Widget mic;
  final Widget menu;

  /// The messages of the microphone.
  final Widget pills;

  /// The row of signs under the buttons, at the left; the messages follow
  /// below it.
  final Widget signs;

  /// Non-null: what it understood stands in the row, between [leading] and the
  /// menu, in the place of the microphone. A tall message moves what is below.
  final VoiceControl? messages;

  /// Little room above the speedometer: the messages stand beside the signs.
  final bool tight;

  const TopCorners({
    super.key,
    required this.leading,
    required this.leadingWidth,
    required this.mic,
    required this.menu,
    required this.pills,
    required this.signs,
    this.messages,
    this.tight = false,
  });

  @override
  Widget build(BuildContext context) {
    final messages = this.messages;
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
      child: Stack(
        children: [
          Align(alignment: Alignment.topLeft, child: leading),
          Padding(
            padding: EdgeInsets.only(left: leadingWidth + 8, right: MapMenu.size),
            child: Align(
              alignment: Alignment.topRight,
              child: messages == null ? mic : FadesUnderMicBanner(mic: messages, child: mic),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: MapMenu.size + 4),
                child: Padding(
                  padding: EdgeInsets.only(left: leadingWidth + 8, right: MapMenu.size + 8, bottom: 4),
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: 1,
                    child: messages == null ? null : MicBanner(mic: messages, fontSize: 14),
                  ),
                ),
              ),
              tight
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        signs,
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(alignment: Alignment.topRight, child: pills),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(alignment: Alignment.topLeft, child: signs),
                        Align(alignment: Alignment.topRight, child: pills),
                      ],
                    ),
            ],
          ),
          Align(alignment: Alignment.topRight, child: menu),
        ],
      ),
    );
  }
}

/// Landscape: the menu at the top right of the map, the microphone left of it,
/// and below them, right aligned, the strips and messages. The list of signs
/// stands at the left. The open menu lies over all of them.
class TopRight extends StatelessWidget {
  /// Left of the microphone (the search of the free drive).
  final Widget? leading;
  final Widget mic;
  final Widget menu;
  final List<Widget> below;

  /// Told the height of all but the menu.
  final ValueChanged<double>? onHeight;

  /// What it understood stands left of the buttons at the top of the map; with
  /// less than [leastRoom] it takes the place of all but the menu.
  final VoiceControl messages;
  static const leastRoom = 200.0;

  const TopRight({
    super.key,
    this.leading,
    required this.mic,
    required this.menu,
    required this.below,
    required this.messages,
    this.onHeight,
  });

  @override
  Widget build(BuildContext context) {
    final first = leading;
    return LayoutBuilder(
      builder: (context, box) {
        final buttons =
            48 +
            (first == null ? 0 : 64) +
            (TestLog.instance.on ? 60 : 0) +
            (CameraWatch.instance.running ? CameraSign.target + 8 : 0);
        const menuRoom = MapMenu.size + 8;
        final covers = box.maxWidth - menuRoom - buttons < leastRoom;
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (first != null) ...[first, const SizedBox(width: 8)],
            mic,
          ],
        );
        return Stack(
          alignment: Alignment.topRight,
          children: [
            MeasureHeight(
              onHeight: (h) => onHeight?.call(h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: MapMenu.size + 4),
                    child: Padding(
                      padding: EdgeInsets.only(right: menuRoom + (covers ? 0 : buttons), bottom: 4),
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: MicBanner(mic: messages),
                        ),
                      ),
                    ),
                  ),
                  ...below,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: MapMenu.size + 4),
              child: covers ? FadesUnderMicBanner(mic: messages, child: row) : row,
            ),
            menu,
          ],
        );
      },
    );
  }
}
