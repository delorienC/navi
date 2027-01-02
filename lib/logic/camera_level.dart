import 'dart:math' as math;
import 'dart:ui';

import 'axes_math.dart';
import 'drive_hints.dart' show Axes;
import 'forward_search.dart';

/// Where the road ends in the picture, from how the phone is held: gravity tells how
/// high, also while the car stands; speeding up and braking on a straight road tell how
/// far to the side. The phone may sit at any angle; taken out and put back in another
/// way, all begins anew.
class CameraLevel {
  /// The focal length in shares of the long side of the whole picture: 4.81 mm before a
  /// sensor of 6.55 mm. Usual back cameras have about the same.
  static const focal = .734;

  /// The road rises and falls: gravity is the mean over so many seconds, and no longer
  /// learned after fewer while the car stands, maybe on a hill.
  static const _long = 120.0, _standing = 15.0;

  /// While the car stands only the driver turns the phone; slower (rad/s) is noise.
  /// Turned by more than [_slight] (degrees) what was felt before counts no more, and by
  /// more than [_taken] the phone was taken out.
  static const _noise = .05, _slight = 3.0, _taken = 20.0;

  /// Turned by more than [_moved] (degrees) for [_movedFor] the phone sits another way.
  static const _moved = 10.0, _movedFor = Duration(seconds: 3);

  /// Held as before within this (degrees): what was found then still counts.
  static const sameWay = 6.0;

  /// Sure enough within [_sure] (radians). Farther aside than [_widest] looks no camera
  /// that shall see the road.
  static const _sure = .07, _widest = 1.0;

  Axes? _up, _now;
  double _seconds = 0;
  Duration? _last, _movedSince;

  final _search = ForwardSearch();
  double _turned = 0;
  double _speed = 0;
  Duration? _speedAt;
  double? _heading;

  /// How the phone sat when the car came to a halt, and how far (radians) to the left it
  /// was turned since.
  Axes? _stoodUp;
  double _byHand = 0;
  final _halts = <({Duration at, Axes up, double? aside, double byHand})>[];
  static const _late = Duration(seconds: 3);
  bool _feelsTurns = false;

  /// How far (radians) to the left of the camera the car drives; null while unknown.
  double? _aside;
  bool _fresh = false;

  /// How many stretches of speeding up and braking were looked at.
  int get tried => _search.tried;

  /// The mean push (m/s2) of speeding up and of curves, in the same seconds as [_up]: it
  /// bends what was felt as gravity.
  double _pushAhead = 0, _pushLeft = 0;
  bool _pushed = false;

  /// Up, in the phone's frame; null before the sensors have told.
  Axes? get up {
    final felt = _up;
    if (_seconds < .5 || felt == null) return null;
    final look = _look(felt.unit);
    if (look == null) return felt;
    final road = _turnedLeft(look, felt.unit, _aside ?? 0);
    return felt - road * _pushAhead - felt.unit.cross(road) * _pushLeft;
  }

  static Axes _turnedLeft(Axes flat, Axes u, double by) => flat * math.cos(by) + u.cross(flat) * math.sin(by);

  /// The side is known, too.
  bool get found => up != null && _aside != null;

  /// What was found on an earlier drive; it counts if the phone sits as then.
  ({Axes up, double aside})? _kept;
  ({Axes up, double aside})? get keeps => found && _fresh ? (up: up!, aside: _aside!) : null;
  set kept(({Axes up, double aside})? what) => _kept = what;

  /// One sample: [felt] with gravity (m/s2) and [turn] (rad/s).
  void sample(Duration t, Axes felt, Axes turn) {
    final last = _last;
    _last = t;
    if (last == null || _up == null) {
      _up = _now = felt;
      return;
    }
    final dt = (t - last).inMicroseconds / 1e6;
    if (dt <= 0 || dt > 1) return;
    _now = _now! + (felt - _now!) * math.min(1, dt / 1.5);
    _watchMoved(t);
    if (turn.size > 0) _feelsTurns = true;
    final stands = _speed < .5;
    if (_movedSince == null && (!stands || _seconds < _standing || !_feelsTurns)) {
      _seconds = math.min(_seconds + dt, stands ? math.max(_standing, _seconds) : _long);
      _up = _up! + (felt - _up!) * math.min(1, dt / _seconds);
    }
    final upright = up;
    if (upright == null) return;
    if (stands) _turnedByHand(t, turn, dt);
    _reuse(upright);
    final u = upright.unit;
    final spin = turn.dot(u);
    _turned += spin * dt;
    _search.sample(t, felt, spin, dt);
  }

  /// The driver moves the phone in the car that stands: the road goes along. It counts
  /// for good only if the GPS tells [_late] after it that the car still stands: when it
  /// drives off and turns at once, the GPS tells later, and in a garage not at all.
  void _turnedByHand(Duration t, Axes turn, double dt) {
    if (_halts.isEmpty || t - _halts.last.at >= const Duration(seconds: 1)) {
      _halts.add((at: t, up: _up!, aside: _aside, byHand: _byHand));
    }
    final told = _speedAt ?? Duration.zero;
    while (_halts.length > 1 && told - _halts[1].at >= _late) {
      _halts.removeAt(0);
    }
    final old = _halts.first, before = _stoodUp ??= _up!;
    final far = math.max(old.up.apart(before), old.byHand.abs() * 180 / math.pi);
    if (far > _taken) return _restart(_now!);
    if (far > _slight) {
      _search.clear();
    }
    if (turn.size < _noise) return;
    final around = turn.dot(_up!.unit) * dt;
    _up = _up! + _up!.cross(turn) * dt;
    if (_aside case final aside?) _aside = aside - around;
    _byHand += around;
  }

  /// The car drives: what was taken for the hand of the driver just now was the car.
  void _droveOff() {
    if (_halts.isEmpty) return;
    final old = _halts.first;
    _up = old.up;
    _aside = old.aside;
    _halts.clear();
    _stoodUp = null;
    _byHand = 0;
  }

  void _restart(Axes now) {
    final kept = _kept, last = _last, speed = _speed;
    clear();
    _kept = kept;
    _up = _now = now;
    _last = last;
    _speed = speed;
  }

  /// The direction of the camera without its slope; null if it looks up or down.
  static Axes? _look(Axes u) {
    const back = (x: 0.0, y: 0.0, z: -1.0);
    final flat = back - u * back.dot(u);
    return flat.size < .5 ? null : flat.unit;
  }

  void _reuse(Axes up) {
    final kept = _kept;
    if (kept == null || _aside != null || _seconds < 1 || up.apart(kept.up) > sameWay) return;
    _aside = kept.aside;
  }

  void _watchMoved(Duration t) {
    if (_pushed || (up ?? _up!).apart(_now!) < _moved) {
      _movedSince = null;
      return;
    }
    final since = _movedSince ??= t;
    if (t - since < _movedFor) return;
    _restart(_now!);
  }

  /// The speed (m/s) and the course (degrees) of the GPS.
  void speed(Duration t, double ms, double? heading) {
    final last = _speedAt;
    if (last != null && t - last < const Duration(milliseconds: 900)) return;
    final faster = ms - _speed, seconds = last == null ? 0.0 : (t - last).inMicroseconds / 1e6;
    final old = _heading, spun = _turned, turned = spun.abs();
    _speedAt = t;
    _heading = heading;
    _turned = 0;
    final mean = ms + faster.abs() / 2;
    final bend = old == null || heading == null ? 0.0 : ((heading - old + 540) % 360 - 180) * math.pi / 180;
    if (last != null && seconds <= 3) {
      // The course grows to the right.
      final toLeft = turned > bend.abs() ? spun : -bend;
      _push(faster / seconds, mean * toLeft / seconds, seconds);
    }
    _speed = ms;
    if (ms >= .5) _droveOff();
    _search.fix(t, ms, heading);
    final best = _search.found, now = up;
    if (best == null || best.error > _sure || now == null) return;
    final u = now.unit, look = _look(u);
    if (look == null) return;
    final aside = math.atan2(best.ahead.dot(u.cross(look)), best.ahead.dot(look)) - best.bent;
    if (aside.abs() > _widest) return;
    _aside = aside;
    _fresh = true;
  }

  void _push(double ahead, double left, double seconds) {
    _pushed = ahead.abs() > .7 || left.abs() > .7;
    final stands = _speed < .5 && ahead.abs() < .5 && _feelsTurns && _seconds >= _standing;
    if (_movedSince != null || stands) return; // [_up] stays, too
    final part = math.min(1, seconds / math.max(_seconds, seconds));
    _pushAhead += (ahead - _pushAhead) * part;
    _pushLeft += (left - _pushLeft) * part;
  }

  /// For the test log: how it went, without any place.
  Map<String, Object?> toJson() {
    double short(double v) => double.parse(v.toStringAsFixed(3));
    return {
      'tried': tried,
      'up': [
        if (up case final u?) ...[short(u.x), short(u.y), short(u.z)],
      ],
      'aside': _aside == null ? null : short(_aside!),
      if (_search.found case (:final ahead, :final error, :final rest, :final bent)?)
        'found': [short(ahead.size), short(error), short(rest), short(bent)],
    };
  }

  /// Where the road ends, see SignArch, in a picture that has to be turned clockwise by
  /// [rotation] until it is upright; null while the phone does not tell, and if it lies
  /// flat or looks elsewhere. Without the side the middle is taken.
  Offset? endAt(int rotation) {
    final raw = up;
    if (raw == null) return null;
    final u = raw.unit, look = _look(u);
    if (look == null) return null;
    final aside = _aside ?? 0;
    final road = _turnedLeft(look, u, aside);
    final (right, above) = switch (rotation % 360) {
      0 => ((x: 0.0, y: -1.0, z: 0.0), (x: 1.0, y: 0.0, z: 0.0)),
      180 => ((x: 0.0, y: 1.0, z: 0.0), (x: -1.0, y: 0.0, z: 0.0)),
      270 => ((x: -1.0, y: 0.0, z: 0.0), (x: 0.0, y: -1.0, z: 0.0)),
      _ => ((x: 1.0, y: 0.0, z: 0.0), (x: 0.0, y: 1.0, z: 0.0)),
    };
    final far = -road.z;
    if (u.dot(above) < .5 || far < .3) return null;
    return Offset(road.dot(right) / far * focal, -road.dot(above) / far * focal);
  }

  /// Nothing is known any more; the phone may sit another way now.
  void clear() {
    _up = _now = _last = _movedSince = _speedAt = _heading = _aside = _stoodUp = null;
    _seconds = _turned = _speed = _byHand = 0;
    _pushAhead = _pushLeft = 0;
    _fresh = _pushed = false;
    _halts.clear();
    _search
      ..clear()
      ..tried = 0;
  }
}
