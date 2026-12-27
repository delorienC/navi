import 'package:material_ui/material_ui.dart';

import '../logic/note_settings.dart';
import '../texts.dart';
import 'app_theme.dart';

/// The settings for notes to OpenStreetMap:
/// a switch "ask before the drive" and, when it is off, the fixed answer.
class NoteSettingsGroup extends StatelessWidget {
  final NoteSettings settings;
  final ValueChanged<NoteSettings> onChanged;

  const NoteSettingsGroup({super.key, required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final fixed = !settings.ask;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(Texts.osmSettingAnswerTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        SwitchListTile(
          key: const ValueKey('note-ask-switch'),
          contentPadding: EdgeInsets.zero,
          minTileHeight: 56,
          title: const Text(Texts.osmSettingAskTitle),
          subtitle: const Text(Texts.osmSettingAskInfo),
          value: settings.ask,
          onChanged: (v) => onChanged(settings.copyWith(ask: v)),
        ),
        SegmentedButton<bool>(
          key: const ValueKey('note-answer'),
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
          segments: const [
            ButtonSegment(value: true, label: Text(Texts.osmSettingSend)),
            ButtonSegment(value: false, label: Text(Texts.osmSettingDontSend)),
          ],
          selected: {settings.send},
          onSelectionChanged: fixed ? (s) => onChanged(settings.copyWith(send: s.first)) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(Texts.osmSettingAnswerInfo, style: TextStyle(color: context.softTextColor)),
        ),
      ],
    );
  }
}
