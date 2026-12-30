import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import 'navi_controller.dart';
import 'sign_sightings.dart';
import 'voice_control.dart';

/// What became of a sign that was read, for the test log.
enum SeenAs { entered, known, follows, turned }

/// Puts in the signs the camera has read where they stand: as if the driver had said
/// them when passing.
class CameraEntry {
  /// A sign of the usual size this many pixels wide is one metre away, see
  /// [SignSighting]: 60 cm seen by a back camera with 3264 pixels per row.
  static const _pixelMetres = 850.0;
  static const _farthest = 40.0;

  /// Turned by more than this (degrees) before it, the car did not pass the sign.
  static const _turned = 50.0;

  final void Function(SignSighting sign, SeenAs how) _done;
  final void Function(Seen what) _agrees;

  /// [done] is told what became of each sign, [agrees] of one that brought nothing new.
  CameraEntry(this._done, this._agrees);

  /// The same sign stands on both sides of the road, or is read twice.
  static const _twice = Duration(seconds: 8);
  final _entered = <Seen, DateTime>{};

  final _waiting = <({SignSighting sign, LatLng at, double ahead})>[];
  Future<void> _running = Future.value();

  void clear() => _waiting.clear();

  /// [sign] is read and out of view; it goes in as soon as the car is beside it.
  void add(SignSighting sign) {
    final at = sign.place;
    if (at == null) return;
    if (sign.follows) return _done(sign, SeenAs.follows);
    final ahead = (_pixelMetres / sign.last.ring.diameter).clamp(0.0, _farthest);
    _waiting.add((sign: sign, at: at, ahead: ahead));
  }

  /// The car is at a new place.
  void drive(NaviController c) {
    final me = c.me;
    if (me == null) return;
    for (final w in _waiting.toList()) {
      final from = w.sign.heading, to = c.heading;
      if (from != null && to != null && angleBetween(from, to) > _turned) {
        _waiting.remove(w);
        _done(w.sign, SeenAs.turned);
      } else if (distanceMeters(w.at, me) >= w.ahead) {
        _waiting.remove(w);
        // One after the other: each knows what the one before has changed.
        _running = _running.then((_) => _enter(c, w.sign)).catchError((Object _) {});
      }
    }
  }

  Future<void> _enter(NaviController c, SignSighting sign) async {
    if (c.isDisposed) return;
    final what = sign.what!;
    final last = _entered[what], now = c.limits.clock;
    final known =
        (last != null && now.difference(last) < _twice) ||
        (what.kmh != null && what.kmh == c.limits.shownLimit) ||
        !await c.mic.enterSeen(what);
    if (!known) _entered[what] = now;
    if (known) _agrees(what);
    _done(sign, known ? SeenAs.known : SeenAs.entered);
  }
}
