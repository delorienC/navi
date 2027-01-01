import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../services/speed_way.dart';
import '../texts_camera.dart';
import 'camera_side.dart';
import 'game/sign_kind.dart';
import 'navi_controller.dart';
import 'seen_signs.dart';
import 'sign_reading.dart';
import 'sign_sightings.dart';
import 'trip_inputs.dart';
import 'voice_control.dart';

/// What became of a sign that was read, for the test log.
enum SeenAs { entered, known, follows, turned, asked, elsewhere }

/// Puts in the signs the camera has read where they stand: as if the driver had said
/// them when passing.
class CameraEntry {
  /// A sign of the usual size this many pixels wide is one metre away: 60 cm seen by a
  /// back camera with 3264 pixels per row (4.81 mm before a sensor of 6.55 mm).
  static const _pixelMetres = 1400.0;
  static const _farthest = 60.0;

  /// Turned by more than this (degrees) before it, the car did not pass the sign.
  static const _turned = 50.0;

  final void Function(SignSighting sign, SeenAs how) _done;
  final void Function(Seen what) _agrees;

  /// [done] is told what became of each sign, [agrees] of one that brought nothing new.
  CameraEntry(this._done, this._agrees);

  /// The same sign stands on both sides of the road, or is read twice.
  static const _twice = Duration(seconds: 8);
  final _entered = <(Seen, SignPlate?), DateTime>{};

  /// Signs that may be for those who turn off, and until when the car may still do so.
  static const _mayTurnOff = Duration(seconds: 20);
  ({
    Seen what,
    SignPlate? plate,
    DateTime at,
    LatLng place,
    double? heading,
    NaviController c,
    SignShot? cut,
    bool glimpsed,
  })?
  _asked;

  /// Limits that were seen too shortly to be sure are asked about so often at most.
  static const _glimpseEvery = Duration(seconds: 15);
  DateTime? _glimpsedAt;

  final _waiting = <({SignSighting sign, LatLng at, double ahead})>[];
  Future<void> _running = Future.value();

  /// Limits that went by before they could be read surely, not asked about yet.
  final _glimpses = <SignSighting>[];

  void clear() {
    _waiting.clear();
    _glimpses.clear();
    _askLater();
  }

  /// "Nein" to the question just put, and only to that one: nobody asks again.
  void Function() _refused() {
    final mine = _asked;
    return () {
      if (_asked == mine) _asked = null;
    };
  }

  /// The driver did not answer: the question comes again after the drive. One with a
  /// plate does not, as a saved limit would hold without what the plate says.
  void _askLater() {
    final asked = _asked;
    _asked = null;
    if (asked == null || asked.c.isDisposed || asked.what.kmh == null) return;
    if (asked.plate != null && asked.plate!.kind != PlateKind.other) return;
    final inputs = asked.c.tripInputs, kmh = asked.what.kmh;
    if (inputs.entries.any((e) => e.kind == TripKind.limit && e.sign == kmh && !e.when.isBefore(asked.at))) return;
    inputs.add(
      TripKind.asked,
      asked.place,
      asked.heading,
      sign: kmh,
      heard: CameraTexts.heard,
      picture: asked.cut,
      when: inputs.clock.subtract(asked.c.limits.clock.difference(asked.at)),
    );
  }

  /// [sign] went by before it could be read surely: better a question than nothing.
  /// It is asked about once the limits that stand before it are in: see [drive].
  void glimpsed(SignSighting sign) => _glimpses.add(sign);

  /// Whether [a] is a limit that stands before [b]: seen earlier, or larger in the same picture.
  static bool _before(SignSighting a, SignSighting b) {
    if (a.last.what.kmh == null || a.follows) return false;
    return a.since.isBefore(b.since) || (a.since == b.since && a.first.ring.radius > b.first.ring.radius);
  }

  void _askGlimpsed(NaviController c, SignSighting sign) {
    if (c.isDisposed) return;
    final what = sign.glimpse, place = sign.place, now = c.limits.clock, last = _glimpsedAt;
    if (what == null || place == null || sign.follows || what.kmh == c.limits.shownLimit) return;
    if (CameraSide.turnedAway(sign) || _asked != null) return;
    if (last != null && now.difference(last) < _glimpseEvery) return;
    if (_waiting.any((w) => w.sign.what == what)) return;
    if (_entered.entries.any((e) => e.key.$1 == what && now.difference(e.value) < _twice)) return;
    _glimpsedAt = now;
    _asked = (
      what: what,
      plate: null,
      at: now,
      place: place,
      heading: sign.heading,
      c: c,
      cut: sign.cut,
      glimpsed: true,
    );
    c.mic.askSeen(what, cut: sign.cut, glimpsed: true, no: _refused());
  }

  /// [sign] is read and out of view; it goes in as soon as the car is beside it.
  void add(SignSighting sign) {
    final at = sign.place;
    if (at == null) return;
    if (sign.follows) return _done(sign, SeenAs.follows);
    if (CameraSide.elsewhere(sign)) return _done(sign, SeenAs.elsewhere);
    final ahead = (_pixelMetres / sign.last.ring.diameter).clamp(0.0, _farthest);
    _waiting.add((sign: sign, at: at, ahead: ahead));
  }

  /// The signs that were read and are not put in yet: those [open] in view and those the
  /// car is not beside. Limits are not among them: they hold from their place on.
  List<SignKind> coming(Iterable<SignSighting> open) => {
    for (final s in open.followedBy(_waiting.map((w) => w.sign)))
      if (s.what?.sign case final sign?
          when !CameraSide.elsewhere(s) && !s.follows && s.plate?.kind != PlateKind.lorries)
        ?kindOf(sign),
  }.toList();

  /// The car is at a new place; [open] are the signs still in view.
  void drive(NaviController c, Iterable<SignSighting> open) {
    final me = c.me;
    if (me == null) return;
    final asked = _asked;
    if (asked != null && c.limits.clock.difference(asked.at) > _mayTurnOff) {
      _askLater();
    } else if (asked != null && !asked.glimpsed && c.limits.routeLimits?.onSlipRoad == true) {
      _asked = null; // the car took the exit: the sign was for it
      _running = _running
          .then((_) => c.mic.enterSeen(asked.what, asked.plate, asked.cut))
          .then<void>((_) {})
          .catchError((Object _) {});
    }
    for (final w in _waiting.toList()) {
      final from = w.sign.heading, to = c.heading;
      if (from != null && to != null && angleBetween(from, to) > _turned) {
        _waiting.remove(w);
        _done(w.sign, SeenAs.turned);
      } else if (distanceMeters(w.at, me) >= w.ahead) {
        _waiting.remove(w);
        final others = _forOthers(c, w.sign, me);
        // One after the other: each knows what the one before has changed.
        _running = _running.then((_) => _enter(c, w.sign, others)).catchError((Object _) {});
      }
    }
    for (final s in _glimpses.toList()) {
      if (open.followedBy(_waiting.map((w) => w.sign)).any((o) => _before(o, s))) continue;
      _glimpses.remove(s);
      _running = _running.then((_) => _askGlimpsed(c, s)).catchError((Object _) {});
    }
  }

  /// It may be only for those who turn off. The same sign on the left goes in anyway.
  bool _forOthers(NaviController c, SignSighting sign, LatLng at) {
    final heading = c.heading ?? sign.heading, limits = c.limits.routeLimits;
    if (heading == null || (limits?.onSlipRoad ?? false)) return false;
    final ways = limits?.ways ?? const <SpeedWay>[];
    return CameraSide.maybeForOthers(sign, at: at, heading: heading, ways: ways, route: c.engine?.route.points);
  }

  static SignPlate? _added(NaviController c, Seen what) {
    final me = c.me, kind = what.sign == null ? null : kindOf(what.sign!);
    if (me == null || (what.kmh == null && kind == null)) return null;
    final known = kind == null ? TripWhat.limit(what.kmh!) : TripWhat.sign(kind);
    return c.tripInputs.plates.at(known, me, c.heading);
  }

  Future<void> _enter(NaviController c, SignSighting sign, bool others) async {
    if (c.isDisposed) return;
    final what = sign.what!;
    // What the driver has added here counts like read.
    final plate = _added(c, what) ?? sign.plate;
    if (plate?.kind == PlateKind.lorries) return _done(sign, SeenAs.elsewhere);
    final wet = plate?.kind == PlateKind.wet && what.kmh != null;
    final turnsOff = others || (what.kmh != null && const {PlateKind.left, PlateKind.right}.contains(plate?.kind));
    if ((turnsOff || wet) && what.kmh != c.limits.shownLimit) {
      // Taking the exit answers the question about the exit, not that about the rain.
      _askLater(); // the one before
      _asked = wet || c.me == null
          ? null
          : (
              what: what,
              plate: plate,
              at: c.limits.clock,
              place: c.me!,
              heading: c.heading,
              c: c,
              cut: sign.cut,
              glimpsed: false,
            );
      c.mic.askSeen(what, plate: plate, cut: sign.cut, no: _refused());
      return _done(sign, SeenAs.asked);
    }
    if (what.kmh != null) _askLater(); // a newer limit: no answer on the road any more
    // The limit that holds already may get its hours or its length only now.
    final more = plate != null && const {PlateKind.length, PlateKind.distance, PlateKind.hours}.contains(plate.kind);
    final last = _entered[(what, plate)], now = c.limits.clock;
    final known =
        (last != null && now.difference(last) < _twice) ||
        (!more && what.kmh != null && what.kmh == c.limits.shownLimit) ||
        !await c.mic.enterSeen(what, plate, sign.cut);
    if (!known) _entered[(what, plate)] = now;
    if (known) _agrees(what);
    _done(sign, known ? SeenAs.known : SeenAs.entered);
  }
}
