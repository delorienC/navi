import 'package:material_ui/material_ui.dart';

import '../logic/voice_command.dart';
import '../logic/voice_control.dart';
import '../texts_commands.dart';
import '../traffic_models.dart';
import '../widgets/app_theme.dart';
import '../widgets/palette.dart';
import '../widgets/test_call_panel.dart';
import '../widgets/town_sign.dart';
import '../widgets/traffic_symbols.dart';

/// The page that lists every voice command, to learn them at rest. With [mic] it has the test announcement.
class VoiceCommandsScreen extends StatelessWidget {
  final VoiceControl? mic;
  const VoiceCommandsScreen({super.key, this.mic});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(CommandTexts.pageTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(CommandTexts.intro, style: TextStyle(fontSize: 16)),
                const SizedBox(height: 12),
                if (mic != null) ...[TestCallPanel(mic: mic!), const SizedBox(height: 12)],
                for (var i = 0; i < CommandTexts.entries.length; i++)
                  _CommandCard(CommandTexts.entries[i], highlighted: i == 0),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: const Text(
                    CommandTexts.tipsTitle,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ),
                for (final tip in CommandTexts.tips)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(tip, style: TextStyle(fontSize: 16, color: context.softTextColor)),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () => Navigator.pop(context),
                  child: const Text(CommandTexts.closeButton),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommandCard extends StatelessWidget {
  final CommandEntry entry;
  final bool highlighted;
  const _CommandCard(this.entry, {required this.highlighted});

  @override
  Widget build(BuildContext context) {
    final soft = TextStyle(fontSize: 14, color: context.softTextColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        container: true,
        label: entry.semantics,
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.raisedColor,
              borderRadius: BorderRadius.circular(12),
              border: highlighted ? Border.all(color: routeBlue, width: 2) : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 44,
                  child: Align(alignment: Alignment.topLeft, child: _symbol(entry.result)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Text(CommandTexts.sayLabel, style: soft),
                      Text('„${entry.say}“', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      if (entry.alsoSay.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('${CommandTexts.alsoLabel}: ${entry.alsoSay.map((s) => '„$s“').join(', ')}', style: soft),
                      ],
                      const SizedBox(height: 8),
                      Text(CommandTexts.effectLabel, style: soft),
                      Text(entry.effect, style: const TextStyle(fontSize: 16)),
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

  Widget _symbol(VoiceCommand c) => switch (c) {
    UndoLast() => const Icon(Icons.undo),
    StartTown() => const TownSign(width: 36),
    RemoveTown(:final end) => TownSign(width: 36, ended: end),
    EndTown() => const TownSign(width: 36, ended: true),
    TestCall() => const Icon(Icons.campaign),
    SetGame() => const Icon(Icons.emoji_events),
    Advance() => const Icon(Icons.arrow_upward),
    ReportSigns() || RemoveSign() => const Icon(Icons.signpost),
    StartRoadworks() || EndRoadworks() => const TrafficSymbol(kind: TrafficKind.roadworks, size: 32),
    ReportClosure() => const TrafficSymbol(kind: TrafficKind.closure, size: 32),
    ReportJam() => const TrafficSymbol(kind: TrafficKind.jam, size: 32),
    _ => Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: hazardRed, width: 4),
      ),
    ),
  };
}
