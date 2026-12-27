import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/voice_level.dart';
import '../texts_sound.dart';
import 'map_menu.dart';

/// The icon of a sound level: the shape tells them apart, not the colour.
IconData soundIcon(VoiceLevel l) => switch (l) {
  VoiceLevel.on => Icons.volume_up,
  VoiceLevel.warningsOnly => Icons.warning_amber_rounded,
  VoiceLevel.off => Icons.volume_off,
};

/// The sound button of the menu: a tap goes on → only warnings → off → on,
/// shows a short note, says the new level (not for "off") and tells the
/// screen reader.
MapMenuEntry soundMenuEntry(BuildContext context, NaviController c) {
  final level = c.voiceLevel;
  return MapMenuEntry(
    icon: soundIcon(level),
    tooltip: SoundTexts.menuTitle,
    note: SoundTexts.menuLine(level),
    semantics: SoundTexts.tooltip(level),
    keepOpen: true,
    onTap: () {
      final now = c.toggleVoice();
      final spoken = SoundTexts.spoken(now);
      if (spoken != null) c.warn(spoken);
      final messenger = ScaffoldMessenger.maybeOf(context);
      final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
      final text = SoundTexts.snack(now);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: const Duration(seconds: 2),
            // Landscape: a floating note of 360 dp, not across the whole width.
            behavior: landscape ? SnackBarBehavior.floating : null,
            width: landscape ? 360 : null,
          ),
        );
      SemanticsService.sendAnnouncement(View.of(context), text, Directionality.of(context));
    },
  );
}
