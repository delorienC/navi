import 'dart:math';

import 'package:latlong2/latlong.dart';

import '../services/sign_reader/sign_reader.dart';

/// Something round and red that may be a limit, followed from picture to picture.
class SignSighting {
  RingLook last;
  final DateTime since;
  DateTime seenAt;

  /// Where the car was at the last picture with it.
  LatLng? place;

  /// It is out of view.
  bool past = false;

  int pictures = 0;

  /// How much speaks for each limit: a sure picture counts more than two poor ones.
  final _for = <int, double>{};
  final _times = <int, int>{};
  double _clearest = 0;

  /// The limit it shows, null while it is not read.
  int? kmh;

  SignSighting(this.last, this.since, this.place) : seenAt = since {
    _count(last);
  }

  /// How sure the best picture was.
  double get score => _clearest;

  void _count(RingLook look) {
    last = look;
    pictures++;
    if (look.sure < .4) return;
    _for[look.kmh] = (_for[look.kmh] ?? 0) + look.sure * look.sure;
    _times[look.kmh] = (_times[look.kmh] ?? 0) + 1;
    _clearest = max(_clearest, look.sure);
  }

  /// Sure when two pictures agree and little speaks for another limit. A sign that
  /// is gone and was in one picture only must have been very clear.
  int? _judge({required bool gone}) {
    if (_for.isEmpty) return null;
    final best = _for.entries.reduce((a, b) => b.value > a.value ? b : a);
    final others = _for.values.fold(0.0, (s, v) => s + v) - best.value;
    if (others > best.value * .35) return null;
    if (_times[best.key]! >= 2 && best.value >= (gone ? 1.0 : 1.3)) return best.key;
    if (gone && pictures == 1 && best.value >= .96 && last.ring.diameter >= 32) return best.key;
    return null;
  }
}

/// Reads signs in peace: a sign is noticed first and its place kept, and what it
/// shows is told when enough pictures agree, if need be after the car has passed.
class SignSightings {
  /// Not seen for so long: the car has passed it.
  static const gone = Duration(milliseconds: 900);

  final _open = <SignSighting>[];

  /// Signs in view that may be limits.
  Iterable<SignSighting> get open => _open;

  void clear() => _open.clear();

  /// Takes the rings of one picture. [noticed]: seen in a second picture;
  /// [read]: its limit is known now.
  ({List<SignSighting> noticed, List<SignSighting> read}) add(List<RingLook> looks, DateTime now, {LatLng? place}) {
    final noticed = <SignSighting>[], read = <SignSighting>[];
    final free = _open.toSet();
    for (final look in looks.where((l) => l.chance >= .5)) {
      final same = free.where((s) => _same(s.last, look)).fold<SignSighting?>(null, (a, b) {
        return a == null || _apart(b.last, look) < _apart(a.last, look) ? b : a;
      });
      if (same == null) {
        _open.add(SignSighting(look, now, place));
        continue;
      }
      free.remove(same);
      same
        .._count(look)
        ..seenAt = now
        ..place = place;
      if (same.pictures == 2) noticed.add(same);
    }
    for (final s in _open.toList()) {
      final past = s.past = now.difference(s.seenAt) > gone;
      if (s.kmh == null) {
        s.kmh = s._judge(gone: past);
        if (s.kmh != null) read.add(s);
      }
      if (past) _open.remove(s);
    }
    return (noticed: noticed, read: read);
  }

  static double _apart(RingLook a, RingLook b) => max((a.ring.x - b.ring.x).abs(), (a.ring.y - b.ring.y).abs());

  /// A sign comes nearer from picture to picture: it moves and grows a little.
  static bool _same(RingLook a, RingLook b) {
    final grown = b.ring.radius / a.ring.radius;
    return grown > .6 && grown < 2 && _apart(a, b) < max(a.ring.radius, b.ring.radius) * 6;
  }
}
