import 'logic/voice_level.dart';

/// Texts of the sound button with three levels (Diana).
class SoundTexts {
  static const on = 'An';
  static const warningsOnly = 'Nur Warnungen';
  static const off = 'Aus';

  static const menuTitle = 'Ton';
  static String menuLine(VoiceLevel l) => switch (l) {
        VoiceLevel.on => 'Ton: an',
        VoiceLevel.warningsOnly => 'Ton: nur Warnungen',
        VoiceLevel.off => 'Ton: aus',
      };

  /// Tooltip and semantics: now, and what a tap does.
  static String tooltip(VoiceLevel l) => switch (l) {
        VoiceLevel.on => 'Ton: an. Tippen schaltet auf nur Warnungen.',
        VoiceLevel.warningsOnly => 'Ton: nur Warnungen. Tippen schaltet den Ton aus.',
        VoiceLevel.off => 'Ton: aus. Tippen schaltet den Ton an.',
      };

  /// Snackbar after switching.
  static String snack(VoiceLevel l) => switch (l) {
        VoiceLevel.on => 'Ton an',
        VoiceLevel.warningsOnly => 'Nur Warnungen',
        VoiceLevel.off => 'Ton aus',
      };

  /// Spoken after switching; null for off (nothing is said).
  static String? spoken(VoiceLevel l) => switch (l) {
        VoiceLevel.on => 'Ton an',
        VoiceLevel.warningsOnly => 'Nur Warnungen',
        VoiceLevel.off => null,
      };

  static const explain =
      'An: Navi sagt alles an. Nur Warnungen: keine Abbiegehinweise, nur Warnungen und Gefahren. Aus: Navi sagt nichts an.';
  static const farTooFastNote =
      'Bist du viel zu schnell, warnt Navi vor einem Limit auch bei „Nur Warnungen“.';
}
