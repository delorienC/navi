import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/listen_health.dart';
import '../logic/test_log.dart';
import '../logic/voice_control.dart';
import '../texts_mic.dart';
import 'map_menu.dart';
import 'palette.dart';

/// The round microphone indicator beside the menu button (layout by Susi).
/// Nothing shows while the microphone is off and nothing went wrong. What it
/// understood or why it stopped stands in [MicPills] below.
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
      listenable: mic,
      builder: (context, _) {
        final problem = mic.problem;
        if (!mic.on && problem == null) return const SizedBox.shrink();
        final hearing = mic.state == MicState.hearing;
        final deaf = mic.trouble != null;
        final ring = problem != null || deaf ? hazardRed : (hearing ? navGreen : Colors.white);
        return Padding(
          padding: EdgeInsets.only(left: mirrored ? 0 : 8, right: mirrored ? 8 : 0),
          child: Semantics(
            label: problem ?? (deaf ? MicTexts.deafState : hearing ? 'Mikrofon hört ein Wort' : 'Mikrofon hört zu'),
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
              child: Icon(problem != null ? Icons.mic_off : Icons.mic,
                  color: problem != null ? hazardRed : Colors.white, size: 22),
            ),
          ),
        );
      },
    );
  }
}

/// The green "Verstanden: ..." pill for three seconds after a command, and a
/// red pill with the reason when the microphone could not be used. They take
/// the room they are given and wrap: every message is readable as a whole.
class MicPills extends StatelessWidget {
  final VoiceControl mic;

  /// Where a pill narrower than the room stands.
  final CrossAxisAlignment align;

  const MicPills({super.key, required this.mic, this.align = CrossAxisAlignment.start});

  /// True while there is a message to show.
  static bool shown(VoiceControl mic) => mic.banner != null || mic.problem != null || mic.trouble != null;

  /// Widest a pill gets.
  static const maxWidth = 320.0;

  /// Letters from which a message counts as long.
  static const longText = 48;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mic,
      builder: (context, _) {
        final banner = mic.banner, problem = mic.problem, trouble = mic.trouble;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: align, children: [
          if (banner != null)
            mic.bannerUnclear
                ? _pill(Icons.help_outline, banner, unclearAmber, null, maxLines: 2)
                : _pill(Icons.check, banner, navGreen, null),
          if (trouble != null)
            Semantics(
              label: trouble.why == MicTrouble.noNetwork ? MicTexts.deafNoNetworkSemantics : MicTexts.deafNoAnswerSemantics,
              excludeSemantics: true,
              child: _pill(
                  Icons.mic_off,
                  '${trouble.why == MicTrouble.noNetwork ? MicTexts.deafNoNetwork : MicTexts.deafNoAnswer}'
                  '${TestLog.instance.on ? ' (${trouble.error})' : ''}',
                  hazardRed,
                  null),
            ),
          if (problem != null) _pill(Icons.info_outline, problem, hazardRed, mic.dismissProblem),
        ]);
      },
    );
  }

  Widget _pill(IconData icon, String text, Color color, VoidCallback? onTap, {int? maxLines}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Semantics(
          liveRegion: true,
          label: text,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              key: const ValueKey('mic-pill'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                // A long message gets the room of the icon: fewer lines.
                if (text.length <= longText) ...[
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(text,
                      maxLines: maxLines,
                      overflow: maxLines == null ? null : TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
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
