import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../logic/saved_places.dart';
import '../own_map/land_pack.dart';
import '../error_trace.dart';

/// A city, village or part of one; [key] is its name for comparing.
class Town {
  final PlaceKind kind;
  final String name, key;
  final LatLng at;
  Town(this.kind, this.name, this.key, this.at);

  /// How far (m) its streets reach from its middle.
  double get reach => switch (kind) {
    PlaceKind.city => 14000,
    PlaceKind.town => 7000,
    PlaceKind.village || PlaceKind.suburb => 3500,
    PlaceKind.hamlet => 1500,
  };
}

/// The towns of the states on the phone. The maps hold them spread over
/// thousands of tiles; picked out once, the list is kept beside each map.
class TownList {
  /// Added to the name of the map.
  static const ending = '.towns';

  /// The towns of the maps [lands].
  static List<Town> of(Iterable<String> lands) {
    final seen = <String>{};
    return [
      for (final path in lands)
        for (final t in _state(path))
          // Places near a border are in the maps of both states.
          if (seen.add('${t.name} ${t.at.latitude.toStringAsFixed(3)} ${t.at.longitude.toStringAsFixed(3)}')) t,
    ];
  }

  static List<Town> _state(String path) {
    final land = File(path), kept = File('$path$ending');
    try {
      final stat = land.statSync(), stamp = '${stat.size} ${stat.modified.millisecondsSinceEpoch}';
      if (kept.existsSync()) {
        final lines = const LineSplitter().convert(kept.readAsStringSync());
        if (lines.isNotEmpty && lines.first == stamp && lines.last == _end) {
          try {
            return [for (final l in lines.getRange(1, lines.length - 1)) _read(l)];
          } catch (_) {
            // A damaged list: picked out again and written anew.
          }
        }
      }
      final towns = _pick(path);
      try {
        final part = File('${kept.path}.${identityHashCode(towns)}');
        part.writeAsStringSync([stamp, for (final t in towns) _write(t), _end].join('\n'));
        part.renameSync(kept.path); // whole or not at all
      } catch (_) {
        // No room: it is picked out again next time.
      }
      return towns;
    } catch (e) {
      // without the list the search goes on without towns
      ErrorTrace.note('town list', e);
      return const [];
    }
  }

  static const _end = 'end';
  static String _write(Town t) =>
      '${t.kind.index}\t${t.at.latitude.toStringAsFixed(5)}\t${t.at.longitude.toStringAsFixed(5)}\t${t.key}\t${t.name}';
  static Town _read(String line) {
    final p = line.split('\t');
    return Town(PlaceKind.values[int.parse(p[0])], p[4], p[3], LatLng(double.parse(p[1]), double.parse(p[2])));
  }

  static List<Town> _pick(String path) {
    final pack = LandPack.open(path);
    if (pack == null) return const [];
    try {
      final out = <Town>[];
      final zoom = LandPack.levels.last, tiles = 1 << zoom;
      for (final (x, y) in pack.tilesAt(zoom)) {
        for (final p in pack.tile(zoom, x, y)!.places) {
          final n = math.pi * (1 - 2 * (y + p.y / LandPack.extent) / tiles);
          final name = p.name.replaceAll(RegExp(r'\s'), ' '), key = SavedPlaces.normalize(name);
          if (key.isEmpty) continue;
          out.add(
            Town(
              p.kind,
              name,
              key,
              LatLng(
                math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi,
                (x + p.x / LandPack.extent) / tiles * 360 - 180,
              ),
            ),
          );
        }
      }
      return out;
    } finally {
      pack.close();
    }
  }
}
