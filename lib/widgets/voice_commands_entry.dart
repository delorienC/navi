import 'package:material_ui/material_ui.dart';

import '../screens/voice_commands_screen.dart';
import '../texts_commands.dart';
import 'map_menu.dart';

/// Opens the voice command page.
Future<void> openVoiceCommands(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VoiceCommandsScreen()));

/// The menu entry under "Mikrofon".
MapMenuEntry voiceCommandsMenuEntry(BuildContext context) => MapMenuEntry(
      icon: Icons.record_voice_over,
      tooltip: CommandTexts.menuTitle,
      note: CommandTexts.menuSubtitle,
      onTap: () => openVoiceCommands(context),
    );
