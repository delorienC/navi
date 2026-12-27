import 'dart:math' as math;
import 'dart:typed_data';

import '../road_pack.dart';
import '../speed_limit.dart';
import '../way_store.dart' show RawWay;

/// Road classes of OpenStreetMap a car may use, the biggest first, with the
/// usual speed in km/h.
enum RoadKind {
  motorway(115),
  motorwayLink(60),
  trunk(90),
  trunkLink(50),
  primary(68),
  primaryLink(40),
  secondary(62),
  secondaryLink(40),
  tertiary(52),
  tertiaryLink(35),
  unclassified(42),
  road(30),
  residential(28),
  livingStreet(8),
  service(12);

  final int speed;
  const RoadKind(this.speed);

  bool get isHighway => this == motorway || this == trunk;
  bool get isRamp => this == motorwayLink || this == trunkLink;
  bool get isLink => isRamp || this == primaryLink || this == secondaryLink || this == tertiaryLink;

  /// Used for long stretches far from start and destination.
  bool get isMajor => index <= tertiaryLink.index;

  static const _byTag = {
    'motorway': motorway,
    'motorway_link': motorwayLink,
    'trunk': trunk,
    'trunk_link': trunkLink,
    'primary': primary,
    'primary_link': primaryLink,
    'secondary': secondary,
    'secondary_link': secondaryLink,
    'tertiary': tertiary,
    'tertiary_link': tertiaryLink,
    'unclassified': unclassified,
    'road': road,
    'residential': residential,
    'living_street': livingStreet,
    'service': service,
  };
}

/// What the tags of a road mean for a car.
class RoadType {
  final RoadKind kind;
  final bool forward, backward, roundabout;

  /// Metres per second the route calculation counts with.
  final double pace;

  /// False for a road only for those who live there ("Anlieger frei").
  final bool through;
  const RoadType(this.kind, this.forward, this.backward, this.roundabout, this.pace, {this.through = true});

  static const _closed = {'no', 'private', 'agricultural', 'forestry', 'delivery', 'customers'};

  /// The pace on a road of [kind] with the limit [kmh].
  static double paceFor(RoadKind kind, int kmh) => _pace(math.min(kmh * 0.9, kind.speed * 1.2));

  // Lights, bends and braking: cars are slower on average than the signs.
  static double _pace(double speed) => speed * 0.91 / 3.6;

  /// Null if a car may not use a road with these tags.
  static RoadType? of(Map<String, String> tags) {
    final kind = RoadKind._byTag[tags['highway']];
    final access = tags['motor_vehicle'] ?? tags['vehicle'] ?? tags['access'];
    if (kind == null || (access != null && access.split(';').every(_closed.contains))) return null;
    final roundabout = tags['junction'] == 'roundabout' || tags['junction'] == 'circular';
    var forward = true, backward = true;
    switch (tags['oneway']) {
      case 'yes' || 'true' || '1':
        backward = false;
      case '-1' || 'reverse':
        forward = false;
      case 'no':
        break;
      default:
        backward = !(roundabout || kind == RoadKind.motorway || kind == RoadKind.motorwayLink);
    }
    var speed = kind.speed.toDouble();
    final limit = parseMaxSpeed(tags['maxspeed']);
    if (limit.kind == SpeedLimitKind.value) {
      final driven = limit.kmh! * 0.9;
      speed = driven < speed ? driven : math.min(driven, speed * 1.2);
    } else if (limit.kind == SpeedLimitKind.none && kind == RoadKind.motorway) {
      speed = 122;
    }
    if (access == 'destination') speed *= 0.4;
    return RoadType(kind, forward, backward, roundabout, _pace(speed), through: access != 'destination');
  }
}

class Road {
  final int id;
  final RoadType type;
  final String name, ref;

  /// Coordinates in 1e-5 degrees.
  Int32List lat, lon;
  Road(this.id, this.type, this.name, this.ref, this.lat, this.lon);

  int get length => lat.length;
}

/// A point as one number, so that equal points of two roads meet.
int pointKey(int lat, int lon) => lat * 100000000 + lon;

typedef Rule = ({int from, int to, bool only});

/// The roads of a part of the file.
class RoadSet {
  final roads = <Road>[];

  /// Turn rules and closed points by [pointKey].
  final rules = <int, List<Rule>>{};
  final closed = <int>{};
  final _seen = <int>{};

  /// The road types of each file's tag sets (each file numbers its own).
  final _types = <RoadPack, List<RoadType?>>{};

  /// Adds roads that did not come from a file; they bring no turn rules.
  void addRaw(Iterable<RawWay> ways, bool Function(RoadKind) wanted) {
    for (final w in ways) {
      final type = RoadType.of(w.tags);
      if (type == null || !wanted(type.kind) || w.points.length < 2 || !_seen.add(w.id)) continue;
      roads.add(
        Road(
          w.id,
          type,
          w.name,
          w.ref,
          Int32List.fromList([for (final p in w.points) (p.latitude * 1e5).round()]),
          Int32List.fromList([for (final p in w.points) (p.longitude * 1e5).round()]),
        ),
      );
    }
  }

  /// Adds the roads of one cell of [pack] (see [RoadPack.raw]) that [wanted]
  /// takes; with [named] only those whose name (its number) it takes, too.
  void add(RoadPack pack, Uint8List bytes, bool Function(RoadKind) wanted, {bool Function(int name)? named}) {
    final types = _types[pack] ??= [for (final t in pack.tags) RoadType.of(t)];
    final names = pack.names, b = _Numbers(bytes);
    // Asked once for every kind, not for every road.
    final takes = [for (final k in RoadKind.values) wanted(k)];
    var id = 0;
    for (var ways = b.next(); ways > 0; ways--) {
      id += b.next();
      final type = types[b.next()], name = b.next(), ref = b.next(), n = b.next();
      if (type == null || !takes[type.kind.index] || (named != null && !named(name)) || !_seen.add(id)) {
        b.skip(2 * n);
        continue;
      }
      final lat = Int32List(n), lon = Int32List(n);
      var y = 0, x = 0;
      for (var k = 0; k < n; k++) {
        lat[k] = y += b.signed();
        lon[k] = x += b.signed();
      }
      roads.add(Road(id, type, names[name], names[ref], lat, lon));
    }
    for (var n = b.next(); n > 0; n--) {
      final from = b.next(), to = b.next(), only = b.next() == 1;
      final at = pointKey(b.next(), b.next());
      (rules[at] ??= []).add((from: from, to: to, only: only));
    }
    for (var n = b.next(); n > 0; n--) {
      closed.add(pointKey(b.next(), b.next()));
    }
  }
}

/// The numbers of a cell, one after the other (seven bits a byte).
class _Numbers {
  final Uint8List _b;
  int _i = 0;
  _Numbers(this._b);

  @pragma('vm:prefer-inline')
  int next() {
    var x = _b[_i++];
    if (x < 128) return x;
    var v = x & 127, shift = 7;
    do {
      x = _b[_i++];
      v |= (x & 127) << shift;
      shift += 7;
    } while (x >= 128);
    return v;
  }

  @pragma('vm:prefer-inline')
  int signed() {
    final v = next();
    return v.isEven ? v >> 1 : -((v + 1) >> 1);
  }

  /// Passes over [many] numbers.
  void skip(int many) {
    var i = _i;
    for (var left = many; left > 0; i++) {
      if (_b[i] < 128) left--;
    }
    _i = i;
  }
}
