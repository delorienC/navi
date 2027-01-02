import 'dart:async';

import '../services/sign_reader/sign_reader.dart' show Seen;
import 'sign_sightings.dart';

/// What the card shows while the camera is aligned: a sign that is still being read
/// ([what] null) or what it is.
typedef CameraNote = ({Seen? what});

/// Decides what of the seen signs the card shows and for how long, so that it is calm.
class CameraNotes {
  /// A sign that is being read: at least and at most so long, and how often a new one.
  static const least = Duration(milliseconds: 1500), most = Duration(seconds: 8);
  static const nextNotice = Duration(seconds: 10);

  final void Function() _changed;
  final DateTime Function() _now;
  CameraNotes(this._changed, this._now);

  CameraNote? note;
  SignSighting? _reading;
  DateTime? _noticedAt;
  Timer? _next, _hide;

  void noticed(SignSighting sign) {
    final last = _noticedAt;
    if (note != null || (last != null && _now().difference(last) < nextNotice)) return;
    _noticedAt = _now();
    _reading = sign;
    _show((what: null), most);
  }

  /// [what] stays as long as its sign is in view.
  void hold(Seen what) {
    _next?.cancel();
    _reading = null;
    _show((what: what), least);
  }

  /// The signs in view now: a sign that went by without being read is no longer shown.
  void inView(Iterable<SignSighting> open) {
    final reading = _reading;
    if (reading == null || open.contains(reading)) return;
    _reading = null;
    _next?.cancel();
    final since = _now().difference(_noticedAt!);
    since >= least ? _show(null, Duration.zero) : _next = Timer(least - since, () => _show(null, Duration.zero));
  }

  void _show(CameraNote? what, Duration long) {
    _hide?.cancel();
    final other = what != note;
    note = what;
    if (what != null) {
      _hide = Timer(long, () {
        note = null;
        _reading = null;
        _changed();
      });
    }
    if (other) _changed();
  }

  void clear() {
    _next?.cancel();
    _hide?.cancel();
    note = null;
    _reading = _noticedAt = null;
  }
}
