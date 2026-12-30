import 'dart:async';

import '../services/sign_reader/sign_reader.dart' show Seen;
import 'sign_sightings.dart';

/// What the sign of the camera shows on the drive; the first that holds counts.
enum CameraState { agrees, reading, unread, poor, runs }

/// Why the camera sees poorly.
enum PoorSight { dark, blurred, slow }

/// What the camera tells the driver while it looks for signs: that it reads one, that it
/// could not read one, that it sees poorly. Calm: nothing comes and goes quickly.
class CameraSight {
  /// How long it tells that it saw what holds already.
  static const agreesFor = Duration(seconds: 2);

  /// A sign that is being read: at least and at most so long.
  static const least = Duration(milliseconds: 1500), most = Duration(seconds: 8);

  /// A sign that was not read: so long, and not again within.
  static const unreadFor = Duration(seconds: 3), unreadEvery = Duration(seconds: 10);

  /// So long it must be poor, or good again, before it is told.
  static const settles = Duration(seconds: 5);

  final void Function() _changed;
  final DateTime Function() _now;
  CameraSight(this._changed, this._now);

  /// The camera has just seen what holds already, else null.
  Seen? agrees;

  /// Why the camera sees poorly, null while it sees well.
  PoorSight? poor;

  bool _reading = false, _unread = false;
  SignSighting? _read;
  DateTime? _readAt, _unreadAt, _otherSince;
  Timer? _agreed, _readEnd, _unreadEnd;

  CameraState get state => agrees != null
      ? CameraState.agrees
      : _reading
      ? CameraState.reading
      : _unread
      ? CameraState.unread
      : poor != null
      ? CameraState.poor
      : CameraState.runs;

  void sawAgain(Seen what) {
    agrees = what;
    _agreed?.cancel();
    _agreed = Timer(agreesFor, () {
      agrees = null;
      _changed();
    });
    _changed();
  }

  /// [sign] came into view and is being read.
  void noticed(SignSighting sign) {
    if (_reading) return;
    _reading = true;
    _read = sign;
    _readAt = _now();
    _readEnd?.cancel();
    _readEnd = Timer(most, _stopReading);
    _changed();
  }

  /// The signs in view now, and those that went by without being read.
  void inView(Iterable<SignSighting> open, Iterable<SignSighting> lost) {
    if (_reading && (_read == null || _read!.what != null || !open.contains(_read))) {
      _read = null;
      final left = least - _now().difference(_readAt!);
      _readEnd?.cancel();
      left <= Duration.zero ? _stopReading() : _readEnd = Timer(left, _stopReading);
    }
    // Only a ring in two pictures: a lorry's lamp is no sign that was missed.
    if (!lost.any((s) => s.pictures >= 2 && s.last.what.kmh != null)) return;
    final last = _unreadAt, now = _now();
    if (last != null && now.difference(last) < unreadEvery) return;
    _unreadAt = now;
    _unread = true;
    _unreadEnd?.cancel();
    _unreadEnd = Timer(unreadFor, () {
      _unread = false;
      _changed();
    });
    _changed();
  }

  void _stopReading() {
    if (!_reading) return;
    _reading = false;
    _read = null;
    _changed();
  }

  /// How the newest picture was; null: well.
  void picture(PoorSight? how) {
    if ((how == null) == (poor == null)) {
      _otherSince = null;
      if (how == poor) return;
      poor = how; // still poor, for another reason
      return _changed();
    }
    final since = _otherSince ??= _now();
    if (_now().difference(since) < settles) return;
    _otherSince = null;
    poor = how;
    _changed();
  }

  void clear() {
    for (final t in [_agreed, _readEnd, _unreadEnd]) {
      t?.cancel();
    }
    agrees = poor = null;
    _reading = _unread = false;
    _read = null;
    _readAt = _unreadAt = _otherSince = null;
  }
}
