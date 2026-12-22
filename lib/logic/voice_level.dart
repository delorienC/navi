/// How much Navi says: everything, only warnings, or nothing.
enum VoiceLevel {
  on,
  warningsOnly,
  off;

  /// The level a tap on the sound button switches to.
  VoiceLevel get next => switch (this) {
        VoiceLevel.on => VoiceLevel.warningsOnly,
        VoiceLevel.warningsOnly => VoiceLevel.off,
        VoiceLevel.off => VoiceLevel.on,
      };

  /// Turn instructions and other talk are said only at [on].
  bool get saysAll => this == VoiceLevel.on;

  /// Warnings are said at [on] and [warningsOnly].
  bool get saysWarnings => this != VoiceLevel.off;

  /// The old saved choice true/false (voice on/off).
  static VoiceLevel fromLegacy(bool on) => on ? VoiceLevel.on : VoiceLevel.off;

  static VoiceLevel? parse(String? name) {
    for (final l in values) {
      if (l.name == name) return l;
    }
    return null;
  }
}

/// Is the car "far too fast" for the coming limit: more than 20 km/h over it.
/// Exactly 20 is not, 21 is.
bool farTooFast({required double kmh, required int limit}) => (kmh * 10).round() > (limit + 20) * 10;
