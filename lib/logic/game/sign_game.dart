// ignore_for_file: prefer_initializing_formals
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../services/geo_math.dart';
import '../../services/storage_service.dart';
import '../../texts_game.dart';
import '../navi_controller.dart';
import '../speed_watch.dart';
import 'road_sign.dart';
import 'sign_kind.dart';
import 'sign_run.dart';
import 'sign_spots.dart';
import '../way_ahead.dart';

/// What a batch of reported signs did.
typedef Added = ({List<RoadSign> fresh, List<SignKind> known});

/// The points of a finished trip and of the whole day.
typedef TripScore = ({int signs, int corrections, int today});

/// The state of the game mode: on or off, the saved signs and the points.
/// Listen to it for the views.
class SignGame extends ChangeNotifier {
  /// The same sign within this distance counts once (m).
  static const sameWithin = 50.0;

  /// A correction reaches the nearest matching sign within this (m).
  static const deleteWithin = 200.0;

  /// A sign put in this recently is not meant by "löschen", "zurück" takes it.
  static const freshFor = SpeedWatchRemove.freshFor;

  static const _maxEntries = 3000;

  final StorageService _storage;
  final DateTime Function() _now;
  final void Function(String text)? _say;

  final _runs = SignRuns();
  final _fresh = <int, DateTime>{}; // put in on this trip, and when
  bool _on = false;
  List<RoadSign> _signs = [];
  List<String> _counted = [];
  String _day = '';
  int _points = 0;
  int _tripSigns = 0;
  int _tripCorrections = 0;
  TripScore? _tripScore;
  double _speed = 0;
  int _nextId = 0;
  Future<void>? _loaded;
  Future<void> _saving = Future.value();
  bool _disposed = false;

  SignGame({required StorageService storage, DateTime Function()? now, void Function(String text)? say})
    : _storage = storage,
      _now = now ?? DateTime.now,
      _say = say;

  bool get on => _on;

  /// Told of every new sign the driver reported, and of the end of a
  /// trip, whether the game is on or not.
  void Function(List<RoadSign> fresh)? onAdded;
  void Function()? onTripEnd;

  /// All saved signs, oldest first (for the map).
  List<RoadSign> get signs => List.unmodifiable(_signs);

  /// The driver put [sign] in on this trip.
  bool isFresh(RoadSign sign) => _fresh.containsKey(sign.id);

  /// The trip is over, by the button or parked: from now on its signs are known.
  void forgetFresh() => _fresh.clear();

  /// Points of today.
  int get points => _day == _today ? _points : 0;

  /// Set when a trip with points ended; for the window at the end.
  TripScore? get tripScore => _tripScore;

  void dismissTripScore() {
    _tripScore = null;
    _changed();
  }

  /// What the column next to the speed shows at [me]; empty while off.
  List<SignSpot> spotsNear(
    LatLng me,
    double? heading, {
    bool inTown = false,
    int max = 2,
    double? before,
    SignOnWay? onWay,
  }) => _on
      ? signSpotsNear(_signs, me, heading, inTown: inTown, max: max, left: _runs.left, showFrom: before, onWay: onWay)
      : const [];

  /// One fix of [c]: counts down the signs with a length.
  void drive(NaviController c) {
    final pos = c.me;
    _speed = c.speed;
    if (!_on || pos == null) return;
    _runs.drive(
      _signs,
      pos,
      c.heading,
      speedMs: c.speed,
      route: c.engine?.route,
      along: c.along,
      offRoute: c.nav?.offRoute ?? false,
      wayId: c.limits.wayId(pos, c.heading),
    );
  }

  /// The sign of [kind] saved at [at] holds [meters] from its place on, from
  /// now and on later passes. Returns how it was before, null if there is none.
  RoadSign? lengthen(SignKind kind, LatLng at, double? bearing, int meters) {
    final i = _signs.indexWhere((s) => s.kind == kind && s.isAt(at, bearing, within: sameWithin));
    if (i < 0) return null;
    final before = _signs[i];
    _runs.start(_signs[i] = before.lasting(meters));
    _changed();
    _save();
    return before;
  }

  /// "zurück" after a new length at a sign saved before.
  void unlengthen(RoadSign before) {
    final i = _signs.indexWhere((s) => s.id == before.id);
    if (i < 0) return;
    _signs[i] = before;
    _runs.remove(before.id);
    _changed();
    _save();
  }

  String get _today {
    final d = _now();
    return '${d.year}-${d.month}-${d.day}';
  }

  Future<void> load() => _loaded ??= _load();

  Future<void> _load() async {
    final stored = await _storage.game();
    _on = stored.on;
    _signs = [for (final r in stored.signs) ?RoadSign.decode(r)];
    _counted = [...stored.counted];
    _day = stored.day;
    _points = stored.points;
    _nextId = _signs.fold(0, (m, s) => s.id >= m ? s.id + 1 : m);
    _changed();
  }

  Future<void> setOn(bool on) async {
    await load();
    if (_on == on) return;
    _on = on;
    _runs.clear();
    _changed();
    _save();
  }

  /// Signs seen at [at]; one point for each that is not saved there yet.
  /// [within]: how near (m) the same sign is the one saved.
  Future<Added> add(List<SignKind> kinds, LatLng at, double? bearing, {double? within}) async {
    await load();
    final fresh = <RoadSign>[];
    final known = <SignKind>[];
    for (final kind in kinds) {
      if (_signs.any((s) => s.kind == kind && s.isAt(at, bearing, within: within ?? repeatWithin(_speed)))) {
        known.add(kind);
      } else {
        final sign = RoadSign(id: _nextId++, kind: kind, at: at, bearing: bearing);
        _signs.add(sign);
        fresh.add(sign);
        _fresh[sign.id] = _now();
      }
    }
    if (_signs.length > _maxEntries) _signs.removeRange(0, _signs.length - _maxEntries);
    if (fresh.isNotEmpty) {
      _score(signs: fresh.length);
      fresh.forEach(_runs.said);
      onAdded?.call(fresh);
    }
    return (fresh: fresh, known: known);
  }

  /// "zurück" after [add]: the signs and their points go.
  void takeBack(List<RoadSign> added) {
    final ids = {for (final s in added) s.id};
    _signs.removeWhere((s) => ids.contains(s.id));
    ids.forEach(_runs.remove);
    _score(signs: -added.length);
  }

  /// Deletes the nearest old sign of one of [kinds] in this direction; one
  /// point. [passed] tells how long ago the car drove by a place: such a sign
  /// may lie further behind. One said just now is not meant. Null: none close by.
  Future<RoadSign?> delete(
    Set<SignKind> kinds,
    LatLng at,
    double? bearing, {
    ({double metres, double? bearing})? Function(LatLng at)? passed,
  }) async {
    await load();
    RoadSign? best;
    var nearest = double.infinity;
    for (final s in _signs) {
      final said = _fresh[s.id];
      if (!kinds.contains(s.kind) || said != null && _now().difference(said) <= freshFor) continue;
      final by = passed?.call(s.at);
      if (!RoadSign.sameWay(s.bearing, by == null ? bearing : by.bearing, within: 90)) continue;
      final d = distanceMeters(s.at, at);
      if (by == null && d > deleteWithin) continue;
      final far = by == null ? d : math.min(d, by.metres);
      if (far < nearest) (best, nearest) = (s, far);
    }
    if (best == null) return null;
    _signs.remove(best);
    _runs.remove(best.id);
    _score(corrections: 1);
    return best;
  }

  /// A correction that is not a sign ("Baustelle weg"): one point.
  void correct() => _score(corrections: 1);

  /// "zurück" after [correct].
  void uncorrect() => _score(corrections: -1);

  /// "zurück" after [delete].
  void restore(RoadSign sign) {
    _signs.add(sign);
    _score(corrections: -1);
  }

  /// A sign put down on the check page; points are [grant]ed apart.
  RoadSign insert(SignKind kind, LatLng at, double? bearing) {
    final sign = RoadSign(id: _nextId++, kind: kind, at: at, bearing: bearing);
    reinstate(sign);
    return sign;
  }

  /// Takes a sign away without touching the points.
  void discard(RoadSign sign) {
    _signs.removeWhere((s) => s.id == sign.id);
    _runs.remove(sign.id);
    _changed();
    _save();
  }

  void reinstate(RoadSign sign) {
    _signs.add(sign);
    _changed();
    _save();
  }

  /// "Falsch verstanden": the same place, another sign; the point stays.
  void relabel(RoadSign sign, SignKind kind) {
    final i = _signs.indexWhere((s) => s.id == sign.id);
    if (i < 0) return;
    _signs[i] = RoadSign(
      id: sign.id,
      kind: kind,
      at: _signs[i].at,
      bearing: _signs[i].bearing,
      length: _signs[i].length,
    );
    _runs.remove(sign.id);
    _changed();
    _save();
  }

  /// One point more or less after the trip, from the check page.
  void grant([int by = 1]) {
    final today = _day == _today;
    if ((today ? _points : 0) + by < 0) return;
    if (!today) {
      _day = _today;
      _points = 0;
    }
    _points += by;
    final s = _tripScore;
    if (s != null) _tripScore = (signs: math.max(0, s.signs + by), corrections: s.corrections, today: _points);
    _changed();
    _save();
  }

  /// Takes the point of the input [key] near [at] away; returns how to give
  /// it back, null if it had none.
  void Function()? revokeCounted(String key, LatLng at) {
    String? best;
    var nearest = deleteWithin * 3;
    for (final c in _counted) {
      final p = c.split('|');
      if (p.length != 4 || p[0] != key) continue;
      final d = distanceMeters(LatLng(double.parse(p[1]), double.parse(p[2])), at);
      if (d <= nearest) (best, nearest) = (c, d);
    }
    if (best == null) return null;
    final entry = best;
    _counted.remove(entry);
    grant(-1);
    return () {
      _counted.add(entry);
      grant();
    };
  }

  /// "minus 20 Meter": [sign] stood elsewhere.
  void move(RoadSign sign, LatLng to, [double? bearing]) {
    final i = _signs.indexWhere((s) => s.id == sign.id);
    if (i < 0) return;
    final from = _signs[i].at, way = distanceMeters(from, to);
    final forward = way > 0 && bearing != null && angleBetween(bearingDegrees(from, to), bearing) < 90;
    _runs.movedBack(sign.id, forward ? -way : way);
    _signs[i] = _signs[i].movedTo(to, bearing);
    _changed();
    _save();
  }

  /// A limit, town or roadworks input ([key], e.g. "limit 50") also gives a
  /// point, once per place and direction. Returns what to hand to [uncount],
  /// null if it did not count.
  Future<String?> count(String key, LatLng at, double? bearing) async {
    await load();
    for (final c in _counted) {
      final p = c.split('|');
      if (p.length != 4 || p[0] != key) continue;
      final there = LatLng(double.parse(p[1]), double.parse(p[2]));
      if (distanceMeters(there, at) <= sameWithin && RoadSign.sameWay(double.tryParse(p[3]), bearing)) return null;
    }
    final entry = '$key|${at.latitude}|${at.longitude}|${bearing ?? ''}';
    _counted.add(entry);
    if (_counted.length > _maxEntries) _counted.removeAt(0);
    _score(signs: 1);
    return entry;
  }

  void uncount(String entry) {
    if (_counted.remove(entry)) _score(signs: -1);
  }

  /// The driver ended the trip: keeps the score for the window and says it,
  /// if this trip brought points.
  void endTrip() {
    onTripEnd?.call(); // first: what is checked before the points
    _runs.clear();
    final gained = _tripSigns + _tripCorrections;
    if (_on && gained > 0 && points > 0) {
      _tripScore = (signs: _tripSigns, corrections: _tripCorrections, today: points);
      _say?.call(GameTexts.endSpoken(points));
      _changed();
    }
    _tripSigns = _tripCorrections = 0;
  }

  void _score({int signs = 0, int corrections = 0}) {
    if (_day != _today) {
      _day = _today;
      _points = _tripSigns = _tripCorrections = 0;
    }
    final by = signs + corrections;
    if (_points + by >= 0) _points += by;
    _tripSigns += signs;
    _tripCorrections += corrections;
    _changed();
    _save();
  }

  /// One write after the other, so none overtakes a later one. One that fails
  /// does not stop the next.
  void _save() {
    final on = _on, day = _day, points = _points;
    final signs = [for (final s in _signs) s.encode()], counted = [..._counted];
    _saving = _saving
        .then((_) => _storage.setGame(on: on, signs: signs, counted: counted, day: day, points: points))
        .catchError((Object _) {});
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
