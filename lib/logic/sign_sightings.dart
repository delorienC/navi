import 'dart:math';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart';
import '../services/sign_reader/sign_view.dart';
import 'sign_reading.dart';

/// Something that may be a sign, followed from picture to picture.
class SignSighting {
  SignLook last;
  final SignLook first;
  final DateTime since;
  DateTime seenAt;

  /// Where the car was at the first and at the last picture with it, and its direction.
  final LatLng? from;
  LatLng? place;
  double? heading;

  /// It was told from a lower limit close by only because its number is another: that
  /// one may have been read wrongly here.
  bool split = false;

  /// It is out of view.
  bool past = false;

  int pictures = 0;

  /// How far (m) it stood to the right of where the camera looks; less than 0: left.
  double aside = 0;

  /// The best small picture of it, for the driver to look at after the drive.
  Uint8List? _cut;
  double _cutWorth = 0;

  /// The number of the whole photo it was seen best in, see SignCamera.photo.
  int? photoId;
  SignBox? _box;
  double _photoWorth = 0;

  /// That photo, asked for once the sign is out of view.
  Future<Uint8List?>? photo;

  /// For the check page, with what was read.
  SignShot get cut => (
    cut: _cut,
    photo: photo,
    box: _box,
    reading: what == null ? null : SignReading(what!, plate: plate, unread: _plates.unread),
  );

  void _photographed(({int id, SignBox box})? shot) {
    final worth = last.sure * last.ring.radius;
    if (shot == null || worth <= _photoWorth) return;
    photoId = shot.id;
    _box = shot.box;
    _photoWorth = worth;
  }

  void _keep(Uint8List? picture) {
    final worth = last.sure * last.ring.radius;
    if (picture == null || worth <= _cutWorth) return;
    _cut = picture;
    _cutWorth = worth;
  }

  /// How much speaks for each sign: a sure picture counts more than two poor ones.
  final _for = <Seen, double>{};
  final _times = <Seen, int>{};
  double _clearest = 0;
  final _plates = PlateVotes();

  /// What the plate below it says, null for none.
  SignPlate? get plate => _plates.best;

  /// What it shows, null while it is not read.
  Seen? what;

  SignSighting(this.last, this.since, this.place, [this.heading]) : first = last, from = place, seenAt = since {
    _count(last);
  }

  /// How sure the best picture was.
  double get score => _clearest;

  void _count(SignLook look) {
    last = look;
    pictures++;
    final below = look.plate;
    if (below != null) _plates.add(below, look.plateSure, look.ring.radius * 2);
    if (look.sure < .4) return;
    _for[look.what] = (_for[look.what] ?? 0) + look.sure * look.sure;
    _times[look.what] = (_times[look.what] ?? 0) + 1;
    _clearest = max(_clearest, look.sure);
  }

  /// What it may have been when it went by too quickly to be read: one sign only, and no
  /// poor picture of it. Null if nothing can be said.
  Seen? get glimpse {
    if (what != null || _for.isEmpty || last.ring.diameter < 24) return null;
    final best = _for.entries.reduce((a, b) => b.value > a.value ? b : a);
    final others = _for.values.fold(0.0, (s, v) => s + v) - best.value;
    return best.key.kmh != null && _clearest >= .85 && others <= best.value * .35 ? best.key : null;
  }

  /// It moves along with the car: a sticker on a lorry, not a sign at the road. A sign
  /// gets clearly larger within [_grows] metres and is out of view within [_most].
  bool get follows {
    final a = from, b = place;
    if (a == null || b == null) return false;
    final way = distanceMeters(a, b);
    return way > _most || (way > _grows && last.ring.radius < first.ring.radius * 1.2);
  }

  static const _grows = 30.0, _most = 150.0;

  /// Sure when two pictures agree and little speaks for another sign. A sign that
  /// is gone and was in one picture only must have been very clear.
  Seen? _judge({required bool gone}) {
    if (_for.isEmpty) return null;
    final best = _for.entries.reduce((a, b) => b.value > a.value ? b : a);
    final others = _for.values.fold(0.0, (s, v) => s + v) - best.value;
    if (others > best.value * .35) return null;
    // The other signs come in more shapes: they need two pictures that are quite sure.
    final limit = best.key.kmh != null;
    if (_times[best.key]! >= 2 && best.value >= (limit ? (gone ? 1.0 : 1.3) : 1.6)) return best.key;
    if (limit && gone && pictures == 1 && !split && best.value >= .96 && last.ring.diameter >= 32) return best.key;
    return null;
  }
}

/// Reads signs in peace: a sign is noticed first and its place kept, and what it
/// shows is told when enough pictures agree, if need be after the car has passed.
class SignSightings {
  /// Not seen for so long: the car has passed it.
  static const gone = Duration(milliseconds: 900);

  final _open = <SignSighting>[];

  /// From here on a number counts as read in a single picture.
  static const _sure = .7;

  /// Signs in view.
  Iterable<SignSighting> get open => _open;

  void clear() => _open.clear();

  /// Takes the looks of one picture. [noticed]: seen in a second picture;
  /// [read]: it is known now what it shows; [gone]: read, and the car has passed it;
  /// [lost]: gone without being read. [aside]: see [SignSighting.aside].
  ({List<SignSighting> noticed, List<SignSighting> read, List<SignSighting> gone, List<SignSighting> lost}) add(
    List<SignLook> looks,
    DateTime now, {
    LatLng? place,
    double? heading,
    double Function(SignLook look)? aside,
    Uint8List? Function(SignLook look)? cut,
    ({int id, SignBox box})? Function(SignLook look)? photo,
  }) {
    final lost = <SignSighting>[];
    final noticed = <SignSighting>[], read = <SignSighting>[], passed = <SignSighting>[];
    final free = _open.toSet();
    for (final look in looks.where((l) => l.chance >= .5)) {
      final same = free.where((s) => _same(s.last, look)).fold<SignSighting?>(null, (a, b) {
        return a == null || _apart(b.last, look) < _apart(a.last, look) ? b : a;
      });
      if (same == null) {
        _open.add(
          SignSighting(look, now, place, heading)
            ..split = _open.any((s) => s.last.what.kmh != null && _higher(look, s.last) && _near(s.last, look))
            ..aside = aside?.call(look) ?? 0
            .._keep(cut?.call(look))
            .._photographed(photo?.call(look)),
        );
        continue;
      }
      free.remove(same);
      same
        .._count(look)
        ..seenAt = now
        ..place = place
        ..heading = heading
        .._keep(cut?.call(look))
        .._photographed(photo?.call(look))
        ..aside = aside?.call(look) ?? 0;
      if (same.pictures == 2) noticed.add(same);
    }
    for (final s in _open.toList()) {
      final past = s.past = now.difference(s.seenAt) > gone;
      if (s.what == null) {
        s.what = s._judge(gone: past);
        if (s.what != null) read.add(s);
      }
      if (!past) continue;
      _open.remove(s);
      (s.what != null ? passed : lost).add(s);
    }
    return (noticed: noticed, read: read, gone: passed, lost: lost);
  }

  static double _apart(SignLook a, SignLook b) => max((a.ring.x - b.ring.x).abs(), (a.ring.y - b.ring.y).abs());

  /// A sign comes nearer from picture to picture: it moves and grows a little. Another
  /// limit that is smaller, both read surely, is the next sign behind the first: it comes
  /// to where that one has been. As large or larger it is the same sign, read wrongly once.
  static bool _same(SignLook a, SignLook b) {
    if ((a.what.kmh == null) != (b.what.kmh == null)) return false;
    final sure = a.what.kmh != null && a.sure >= _sure && b.sure >= _sure;
    if (sure && a.what != b.what && b.ring.radius < a.ring.radius * .97) return false;
    return _near(a, b);
  }

  static bool _higher(SignLook a, SignLook b) => (a.what.kmh ?? 0) > (b.what.kmh ?? 0);

  static bool _near(SignLook a, SignLook b) {
    final grown = b.ring.radius / a.ring.radius;
    return grown > .6 && grown < 2 && _apart(a, b) < max(a.ring.radius, b.ring.radius) * 6;
  }
}
