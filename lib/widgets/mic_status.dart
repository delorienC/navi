import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/listen_health.dart';
import '../logic/test_log.dart';
import '../logic/voice_control.dart';
import '../texts_mic.dart';
import '../texts_screen.dart';
import 'camera_badges.dart';
import 'map_menu.dart';
import 'mic_banner.dart';
import 'palette.dart';

/// The round microphone indicator beside the menu button.
/// Nothing shows while the microphone is off and nothing went wrong. What it
/// understood stands in [MicBanner] at the top, why it stopped in [MicPills] below.
class MicStatus extends StatelessWidget {
  final VoiceControl mic;

  /// Left of the menu button: the gap to the button is on the right.
  final bool mirrored;

  /// Stands on the outer side of the sign, also while the microphone is off.
  final Widget beside;

  const MicStatus({super.key, required this.mic, this.mirrored = false, this.beside = const SizedBox.shrink()});

  /// Diameter of the indicator in dp.
  static const size = 40.0;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [beside, _sign()]);

  Widget _sign() {
    return ListenableBuilder(
      listenable: Listenable.merge([mic, mic.headset]),
      builder: (context, _) {
        final problem = mic.problem;
        if (!mic.on && problem == null) return const SizedBox.shrink();
        final hearing = mic.state == MicState.hearing;
        final deaf = mic.trouble != null;
        final headset = mic.headset.value;
        final ring = problem != null || deaf ? hazardRed : (hearing ? navGreen : Colors.white);
        return Padding(
          padding: EdgeInsets.only(left: mirrored ? 0 : 8, right: mirrored ? 8 : 0),
          child: Semantics(
            label:
                problem ??
                (deaf
                    ? MicTexts.deafState
                    : hearing
                    ? (headset ? ScreenTexts.headsetHearsWord : ScreenTexts.micHearsWord)
                    : (headset ? ScreenTexts.headsetListens : ScreenTexts.micListens)),
            excludeSemantics: true,
            child: AnimatedContainer(
              key: const ValueKey('mic-indicator'),
              duration: const Duration(milliseconds: 200),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: stopButton,
                border: Border.all(color: ring, width: hearing ? 5 : 3),
              ),
              child: Icon(
                problem != null ? Icons.mic_off : (headset ? Icons.headset_mic : Icons.mic),
                color: problem != null ? hazardRed : Colors.white,
                size: 22,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Red pills under the microphone with the reason why it could not be used or
/// hears nothing. They wrap: every message is readable as a whole. What was
/// understood stands at the top of the screen, see [MicBanner].
class MicPills extends StatelessWidget {
  final VoiceControl mic;

  /// Where a pill narrower than the room stands.
  final CrossAxisAlignment align;

  const MicPills({super.key, required this.mic, this.align = CrossAxisAlignment.start});

  /// True while there is a message to show.
  static bool shown(VoiceControl mic) => mic.problem != null || mic.trouble != null;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mic,
      builder: (context, _) {
        final problem = mic.problem, trouble = mic.trouble;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align,
          children: [
            if (trouble != null)
              Semantics(
                label: trouble.why == MicTrouble.noNetwork
                    ? MicTexts.deafNoNetworkSemantics
                    : MicTexts.deafNoAnswerSemantics,
                excludeSemantics: true,
                child: _pill(
                  Icons.mic_off,
                  '${trouble.why == MicTrouble.noNetwork ? MicTexts.deafNoNetwork : MicTexts.deafNoAnswer}'
                  '${TestLog.instance.on ? ' (${trouble.error})' : ''}',
                  null,
                ),
              ),
            if (problem != null) _pill(Icons.info_outline, problem, mic.dismissProblem),
            const CameraPill(),
          ],
        );
      },
    );
  }

  Widget _pill(IconData icon, String text, VoidCallback? onTap) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: MicPill(icon: icon, text: text, color: hazardRed, onTap: onTap),
  );
}

/// The "Mikrofon" switch in the menu with the three lines.
MapMenuEntry micMenuEntry(BuildContext context, NaviController c) => MapMenuEntry(
  icon: c.mic.on ? Icons.mic : Icons.mic_off,
  tooltip: MicTexts.switchTitle,
  note: MicTexts.switchNote,
  semantics: MicTexts.switchSemantics(c.mic.on),
  on: c.mic.on,
  keepOpen: true,
  onTap: () => toggleMic(context, c),
);

/// Switches the microphone. The first time the permission is explained
/// before the system asks.
Future<void> toggleMic(BuildContext context, NaviController c) async {
  if (c.mic.on) {
    await c.mic.disable();
    return;
  }
  if (!await c.mic.hasPermission()) {
    if (!context.mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(MicTexts.permissionTitle),
        content: const Text(MicTexts.permissionBody),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text(MicTexts.permissionNo),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 56)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(MicTexts.permissionYes),
          ),
        ],
      ),
    );
    if (yes != true) return;
  }
  await c.mic.enable();
}
