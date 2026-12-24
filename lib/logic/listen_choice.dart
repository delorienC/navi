/// What to do after listening failed.
enum ListenReaction { retry, giveUp }

/// Decides where speech is recognised. The normal recognition of the phone
/// (through the network) comes first: on Dimitrios' phone the one on the
/// device listened and never delivered a word. Without network the device
/// takes over, and the normal way is tried again every minute.
class ListenChoice {
  final DateTime Function() _now;
  ListenChoice({DateTime Function()? now}) : _now = now ?? DateTime.now;

  bool onDevice = false;

  /// So many listenings without a word on the device, then the network again.
  static const quietUntilOther = 2;

  /// The same for a way that is trusted to work: silence is normal there.
  static const quietWhenProven = 12;

  /// After a network error the normal way is tried again so much later.
  static const networkAgainAfter = Duration(minutes: 1);

  int _quiet = 0;
  bool _missing = false; // no language pack on the phone
  DateTime? _netFailedAt;
  bool _netProven = false, _deviceProven = false;
  bool _open = false; // a listening began and nothing came of it yet

  /// The microphone was switched on: the normal way first.
  void reset() {
    _use(device: false);
    _open = false;
    _netFailedAt = null;
  }

  /// A listening begins. If the last one ended without a word and without an
  /// error, it counts as silent too.
  void begins() {
    if (_open) quiet();
    _open = true;
    final failed = _netFailedAt;
    if (onDevice && failed != null && _now().difference(failed) >= networkAgainAfter) {
      _use(device: false);
    }
  }

  /// A listening ended without a word. A normal way that has understood
  /// something is kept: nobody talked.
  void quiet() {
    _open = false;
    if (!onDevice && _netProven) return;
    _nothing();
  }

  void _nothing() {
    _quiet++;
    final patient = !onDevice || _deviceProven;
    if (_quiet < (patient ? quietWhenProven : quietUntilOther)) return;
    if (!onDevice && _missing) return;
    _use(device: !onDevice);
  }

  void _use({required bool device}) {
    onDevice = device;
    _quiet = 0;
  }

  /// Words came in.
  void heard() {
    _open = false;
    _quiet = 0;
    if (onDevice) {
      _deviceProven = true;
    } else {
      _netProven = true;
      _netFailedAt = null;
    }
  }

  /// [error] is the error name of the speech_to_text package.
  ListenReaction failed(String error) {
    _open = false;
    if (error == 'error_permission') return ListenReaction.giveUp;
    if (error == 'error_language_unavailable' || error == 'error_language_not_supported') {
      if (onDevice) _missing = true;
      _use(device: false);
    } else if (error.contains('network') || error.contains('server')) {
      _netFailedAt = _now();
      _use(device: true);
    } else {
      _nothing(); // busy, hanging, crashed: nothing was heard this way either
    }
    return ListenReaction.retry;
  }
}
