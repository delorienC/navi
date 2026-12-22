import 'package:material_ui/material_ui.dart';

import '../logic/voice_control.dart';
import '../screens/voice_commands_screen.dart';
import '../texts_commands.dart';
import 'map_menu.dart';

/// Opens the voice command page.
Future<void> openVoiceCommands(BuildContext context, {VoiceControl? mic}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoiceCommandsScreen(mic: mic)));

/// The menu entry under "Mikrofon".
MapMenuEntry voiceCommandsMenuEntry(BuildContext context, [VoiceControl? mic]) => MapMenuEntry(
      icon: Icons.record_voice_over,
      tooltip: CommandTexts.menuTitle,
      note: CommandTexts.menuSubtitle,
      onTap: () => openVoiceCommands(context, mic: mic),
    );
