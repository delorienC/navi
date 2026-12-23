/// What to do after listening failed.
enum ListenReaction { retry, giveUp }

/// Decides where speech is recognised: on the phone (works without network)
/// or, only if the phone has no language pack, through the network. Short
/// disturbances never change it, and a network error goes back to the phone,
/// so a dead spot does not lock the microphone out.
class ListenChoice {
  bool onDevice = true;

  /// So many listenings in a row without a word are normal before the other
  /// way is tried: a recogniser can listen and never deliver anything.
  static const quietUntilOther = 2;

  /// The same once this way has understood something, or the network failed.
  static const quietWhenProven = 12;

  int _quiet = 0;
  bool _missing = false; // no language pack on the phone
  bool _netFailed = false;
  bool? _proven; // the way that understood something last
  bool _open = false; // a listening began and nothing came of it yet

  /// A listening begins. If the last one ended without a word and without an
  /// error, it counts as silent too.
  void begins() {
    if (_open) quiet();
    _open = true;
  }

  /// A listening ended without a word.
  void quiet() {
    _open = false;
    _quiet++;
    final patient = _proven == onDevice || (onDevice && _netFailed);
    if (_quiet < (patient ? quietWhenProven : quietUntilOther)) return;
    if (!onDevice && _missing) return;
    onDevice = !onDevice;
    _quiet = 0;
  }

  /// Words came in.
  void heard() {
    _open = false;
    _quiet = 0;
    _proven = onDevice;
    if (!onDevice) _netFailed = false;
  }

  /// [error] is the error name of the speech_to_text package.
  ListenReaction failed(String error) {
    _open = false;
    if (error == 'error_permission') return ListenReaction.giveUp;
    if (error == 'error_language_unavailable' || error == 'error_language_not_supported') {
      if (onDevice) _missing = true;
      onDevice = false;
      _quiet = 0;
    } else if (error.contains('network') || error.contains('server')) {
      _netFailed = true;
      onDevice = true;
      _quiet = 0;
    } else {
      quiet(); // busy, hanging, crashed: nothing was heard this way either
    }
    return ListenReaction.retry;
  }
}
