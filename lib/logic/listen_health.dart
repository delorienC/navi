/// Why the microphone is on but hears nothing.
enum MicTrouble {
  /// No network and no German language pack on the phone.
  noNetwork,

  /// The recognition of the phone does not answer.
  noAnswer,
}

/// Notices that listening fails again and again, so the driver is told instead
/// of talking to a deaf microphone.
class ListenHealth {
  /// A single disturbance is over before anybody notices.
  static const failuresUntilTold = 3;

  int _failures = 0;

  /// The name of the last error, for the test mode.
  String lastError = '';

  MicTrouble? get trouble => _failures < failuresUntilTold
      ? null
      : lastError.contains('network') || lastError.contains('server') || lastError.contains('language')
          ? MicTrouble.noNetwork
          : MicTrouble.noAnswer;

  void failed(String error) {
    _failures++;
    lastError = error;
  }

  /// It listened, with or without words.
  void worked() => _failures = 0;
}
