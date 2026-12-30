import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'sign_sightings.dart';

/// What the card shows: a sign that is still being read ([kmh] null) or its limit,
/// and how far behind the car it stands by now, null while it is in view.
typedef CameraNote = ({int? kmh, int? behind});

/// Decides what of the seen signs is shown and for how long, so that the card is calm.
class CameraNotes {
  /// A sign that is being read: at least and at most so long, and how often a new one.
  static const least = Duration(milliseconds: 1500), most = Duration(seconds: 8);
  static const nextNotice = Duration(seconds: 10);

  /// A limit, and when the same one may come again.
  static const showFor = Duration(seconds: 4), again = Duration(seconds: 30);

  /// Nearer than this the sign is as good as here.
  static const _near = 15.0;

  final void Function() _changed;
  final DateTime Function() _now;
  CameraNotes(this._changed, this._now);

  CameraNote? note;
  SignSighting? _reading;
  DateTime? _noticedAt;
  final _readAt = <int, DateTime>{};
  Timer? _next, _hide;

  void noticed(SignSighting sign) {
    final last = _noticedAt;
    if (note != null || (last != null && _now().difference(last) < nextNotice)) return;
    _noticedAt = _now();
    _reading = sign;
    _show((kmh: null, behind: null), most);
  }

  /// [me] gives the place of the car. True if the limit is told, false if it was told a moment ago.
  bool read(SignSighting sign, LatLng? Function() me) {
    final kmh = sign.kmh!, last = _readAt[kmh];
    if (last != null && _now().difference(last) < again) return false;
    _readAt[kmh] = _now();
    _afterLeast(() {
      final place = sign.place, now = me();
      final metres = !sign.past || place == null || now == null ? 0.0 : distanceMeters(place, now);
      _reading = null;
      _show((kmh: kmh, behind: metres < _near ? null : (metres / 10).round() * 10), showFor);
    });
    return true;
  }

  /// While the camera is aligned: a limit stays as long as its sign is in view.
  void hold(int kmh) {
    if (note == null || note!.kmh == kmh) _show((kmh: kmh, behind: null), least);
  }

  /// The signs in view now: a sign that went by without being read is no longer shown.
  void inView(Iterable<SignSighting> open) {
    final reading = _reading;
    if (reading == null || reading.kmh != null || open.contains(reading)) return;
    _reading = null;
    _afterLeast(() => _show(null, Duration.zero));
  }

  void _afterLeast(void Function() then) {
    _next?.cancel();
    final since = note != null && note!.kmh == null ? _now().difference(_noticedAt!) : least;
    if (since >= least) return then();
    _next = Timer(least - since, then);
  }

  void _show(CameraNote? what, Duration long) {
    _hide?.cancel();
    note = what;
    if (what != null) {
      _hide = Timer(long, () {
        note = null;
        _reading = null;
        _changed();
      });
    }
    _changed();
  }

  /// Takes the card away. [forget]: a new drive, every limit may be told again.
  void clear({bool forget = false}) {
    _next?.cancel();
    _hide?.cancel();
    note = null;
    _reading = null;
    if (!forget) return;
    _noticedAt = null;
    _readAt.clear();
  }
}
