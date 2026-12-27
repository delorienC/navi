import 'dart:math' as math;
import 'dart:typed_data';

import '../road_data/road_packs.dart';
import '../road_pack.dart';
import '../way_store.dart' show RawWay;
import 'clip.dart';
import 'land_pack.dart';
import 'map_labels.dart';

/// All lines of one kind on a tile: x, y, … in [MapScene.size] units, line
/// after line, the first number of each in [starts].
typedef SceneShape = ({MapKind kind, Float32List points, Int32List starts});

/// What is to be drawn on one map tile. Only plain data, so it can come from
/// another isolate.
class MapScene {
  /// The width of a tile, as the pictures of the map server have it.
  static const size = 256.0;
  final int zoom;
  final List<SceneShape> shapes;
  final List<MapLabel> labels;
  const MapScene(this.zoom, this.shapes, this.labels);
}

/// Collects what is on a map tile from the files on the phone: land and places
/// from the [LandPack]s, near by the roads from the road files.
class SceneMaker {
  /// From this zoom on all roads are shown, from the road files.
  static const allRoads = 13;

  /// Labels near the edge are looked for this far beyond it (as a share of a
  /// tile), so both tiles come to the same answer.
  static const _around = 1.0;

  final List<LandPack> lands;
  final RoadPacks? roads;
  final _tiles = <(int, int, int), List<LandTile>>{};
  final _cells = <String, List<RawWay>?>{};

  SceneMaker(this.lands, this.roads);

  static SceneMaker open(List<String> landPaths, List<String> roadPaths) =>
      SceneMaker([for (final p in landPaths) ?LandPack.open(p)], RoadPacks.open(roadPaths));

  void close() {
    for (final l in lands) {
      l.close();
    }
    roads?.close();
  }

  /// Null if the phone knows nothing about this tile.
  MapScene? make(int zoom, int x, int y) {
    final sink = _Sink(), labels = <MapLabel>[];
    final any = _land(zoom, x, y, sink, labels);
    final near = zoom >= allRoads && _roads(zoom, x, y, sink, labels);
    if (!any && !near) return null;
    return MapScene(zoom, sink.shapes(), chooseLabels(labels));
  }

  bool _land(int zoom, int x, int y, _Sink sink, List<MapLabel> labels) {
    final level = LandPack.levels.lastWhere((l) => l <= zoom, orElse: () => LandPack.levels.first);
    // The place of the tile in tiles of the file.
    final share = math.pow(2.0, level - zoom).toDouble();
    final left = x * share, top = y * share, scale = MapScene.size / share / LandPack.extent;
    var any = false;
    for (var ty = (top - _around * share).floor(); ty < (top + share + _around * share).ceil(); ty++) {
      for (var tx = (left - _around * share).floor(); tx < (left + share + _around * share).ceil(); tx++) {
        final here = tx < left + share && tx + 1 > left && ty < top + share && ty + 1 > top;
        final dx = (tx - left) / share * MapScene.size, dy = (ty - top) / share * MapScene.size;
        for (final tile in _landTile(level, tx, ty)) {
          any = any || here;
          for (final p in tile.places) {
            final label = placeLabel(p.kind, p.name, p.x * scale + dx, p.y * scale + dy, zoom);
            if (label != null) labels.add(label);
          }
          for (final s in tile.shapes) {
            if (s.kind.isRoad && zoom >= allRoads) continue; // these come from the road files
            for (final line in s.lines) {
              final moved = Float32List(line.length);
              for (var i = 0; i < line.length; i += 2) {
                moved[i] = line[i] * scale + dx;
                moved[i + 1] = line[i + 1] * scale + dy;
              }
              if (here) sink.add(s.kind, moved);
              if (s.name.isEmpty || s.kind.isArea) continue;
              final label = s.kind.isRoad
                  ? refLabel(s.kind, s.name, moved, zoom)
                  : lineLabel(s.kind, s.name, moved, zoom);
              if (label != null) labels.add(label);
            }
          }
        }
      }
    }
    return any;
  }

  bool _roads(int zoom, int x, int y, _Sink sink, List<MapLabel> labels) {
    final packs = roads;
    if (packs == null) return false;
    final n = 1 << zoom;
    double lat(double y) => math.atan(_sinh(math.pi * (1 - 2 * y / n))) * 180 / math.pi;
    double lon(double x) => x / n * 360 - 180;
    final m = zoom >= 15 ? _around : 0.5;
    final south = lat(y + 1 + m), north = lat(y - m), west = lon(x - m), east = lon(x + 1 + m);
    final seen = <int>{};
    var any = false;
    for (var cy = (south * 100).floor(); cy <= (north * 100).floor(); cy++) {
      for (var cx = (west / 0.015).floor(); cx <= (east / 0.015).floor(); cx++) {
        final ways = _cell('${cy}_$cx');
        if (ways == null) continue;
        any = true;
        for (final w in ways) {
          if (!seen.add(w.id)) continue;
          final kind = _kindOf(w.tags['highway']);
          if (kind == null || kind == MapKind.service && zoom < 15) continue;
          final line = Float32List(w.points.length * 2);
          for (var i = 0; i < w.points.length; i++) {
            final p = w.points[i], s = math.sin(p.latitude * math.pi / 180);
            line[i * 2] = ((p.longitude / 360 + 0.5) * n - x) * MapScene.size;
            line[i * 2 + 1] = ((0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n - y) * MapScene.size;
          }
          sink.add(kind, line);
          final label = w.ref.isNotEmpty && kind.index >= MapKind.secondary.index
              ? refLabel(kind, w.ref, line, zoom)
              : null;
          if (label != null) labels.add(label);
          if (w.name.isEmpty) continue;
          final name = lineLabel(kind, w.name, line, zoom);
          if (name != null) labels.add(name);
        }
      }
    }
    return any;
  }

  static double _sinh(double v) => (math.exp(v) - math.exp(-v)) / 2;

  static MapKind? _kindOf(String? highway) => switch (highway?.replaceFirst('_link', '')) {
    'motorway' => MapKind.motorway,
    'trunk' => MapKind.trunk,
    'primary' => MapKind.primary,
    'secondary' => MapKind.secondary,
    'tertiary' => MapKind.tertiary,
    'unclassified' || 'residential' || 'living_street' || 'road' => MapKind.street,
    'service' => MapKind.service,
    _ => null,
  };

  List<LandTile> _landTile(int level, int x, int y) =>
      _kept(_tiles, (level, x, y), 24, () => [for (final l in lands) ?l.tile(level, x, y)]);

  List<RawWay>? _cell(String key) => _kept(_cells, key, 300, () {
    final PackCell? cell = roads!.cell(key);
    return cell?.ways;
  });

  /// The newest [most] answers stay in memory: neighbouring tiles need the same.
  static V _kept<K, V>(Map<K, V> map, K key, int most, V Function() make) {
    final V value;
    if (map.containsKey(key)) {
      value = map.remove(key) as V;
    } else {
      value = make();
      if (map.length >= most) map.remove(map.keys.first);
    }
    return map[key] = value;
  }
}

class _Sink {
  final _points = <MapKind, List<double>>{};
  final _starts = <MapKind, List<int>>{};

  void add(MapKind kind, Float32List line) {
    final parts = kind.isArea ? [clipArea(line, MapScene.size)] : clipLine(line, MapScene.size);
    for (final part in parts) {
      if (part.length < 4) continue;
      final points = _points[kind] ??= [];
      (_starts[kind] ??= []).add(points.length);
      points.addAll(part);
    }
  }

  List<SceneShape> shapes() => [
    for (final k in MapKind.values)
      if (_points[k] case final p?) (kind: k, points: Float32List.fromList(p), starts: Int32List.fromList(_starts[k]!)),
  ];
}
