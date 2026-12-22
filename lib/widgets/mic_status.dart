import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/voice_control.dart';
import '../texts_mic.dart';
import 'map_menu.dart';
import 'palette.dart';

/// The round microphone indicator beside the menu button (layout by Susi),
/// the green "Verstanden: ..." pill for three seconds after a command, and a
/// red pill with the reason when the microphone could not be used. Nothing
/// shows while the microphone is off and nothing went wrong.
class MicStatus extends StatelessWidget {
  final VoiceControl mic;
  const MicStatus({super.key, required this.mic});

  /// Diameter of the indicator in dp.
  static const size = 40.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mic,
      builder: (context, _) {
        final problem = mic.problem;
        if (!mic.on && problem == null) return const SizedBox.shrink();
        final hearing = mic.state == MicState.hearing;
        final ring = problem != null ? hazardRed : (hearing ? navGreen : Colors.white);
        return Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 8),
          Semantics(
            label: problem ?? (hearing ? 'Mikrofon hört ein Wort' : 'Mikrofon hört zu'),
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
          if (mic.banner != null) _pill(context, Icons.check, mic.banner!, navGreen, null),
          if (problem != null) _pill(context, Icons.info_outline, problem, hazardRed, mic.dismissProblem),
        ]);
      },
    );
  }

  /// Room left beside the menu button (56), the indicator (8 + 40), the pill's
  /// own gap (8) and a margin of 12 on each side: the text wraps, never runs off.
  static double pillWidth(BuildContext context) {
    final m = MediaQuery.of(context);
    final free = m.size.width - m.padding.horizontal - (12 + 56 + 8 + size + 8 + 12);
    return free.clamp(120.0, 260.0);
  }

  Widget _pill(BuildContext context, IconData icon, String text, Color color, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: pillWidth(context)),
        child: Semantics(
          liveRegion: true,
          label: text,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              key: const ValueKey('mic-pill'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(28)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(text,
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
