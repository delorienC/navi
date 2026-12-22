import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import 'speed_way.dart';
import 'way_cells.dart';

/// A road as the server sent it: the tags that matter and the geometry.
class RawWay {
  final int id;
  final List<LatLng> points;
  final Map<String, String> tags;
  RawWay(this.id, this.points, this.tags);

  /// The tags the app reads; all others are not worth the space.
  static const keptTags = {
    'highway', 'maxspeed', 'maxspeed:forward', 'maxspeed:backward',
    'maxspeed:conditional', 'oneway', 'junction', 'zone:traffic',
  };

  SpeedWay toWay() => SpeedWay.fromTags(id, points, tags);
}

/// Where the saved data lives.
abstract class WayFile {
  Future<String?> read();
  Future<void> write(String text);
}

/// A file in the app folder (not in the Documents folder, not in a backup:
/// Android backup is off for the app; it holds where the driver has been).
class DiskWayFile implements WayFile {
  File? _file;

  Future<File> _open() async {
    final dir = await getApplicationSupportDirectory();
    return _file ??= File('${dir.path}/road_data.json');
  }

  @override
  Future<String?> read() async {
    final f = await _open();
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> write(String text) async {
    final f = await _open();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(f.path); // a broken write never destroys the old file
  }
}

/// The roads along the routes driven, saved per map cell on the phone. A cell
/// counts as saved only when it was loaded completely. Never throws.
class WayStore {
  static const maxBytes = 20 * 1024 * 1024;

  final WayFile? file;
  final int limit;
  final Map<String, int> _fetched = {}; // cell -> time loaded, ms since epoch
  final Map<String, List<int>> _cells = {};
  final Map<int, RawWay> _ways = {};
  final Map<int, SpeedWay> _built = {};
  Future<void>? _loading;

  /// Memory only if [file] is null (tests).
  WayStore({this.file, this.limit = maxBytes});

  WayStore.onDisk() : this(file: DiskWayFile());

  /// Reads the saved data once; a missing or broken file means empty.
  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    final file = this.file;
    if (file == null) return;
    try {
      final text = await file.read();
      if (text == null) return;
      final json = jsonDecode(text) as Map<String, dynamic>;
      if (json['v'] != 1) return;
      final ways = <int, RawWay>{};
      for (final e in (json['ways'] as Map<String, dynamic>).entries) {
        try {
          final id = int.parse(e.key);
          final list = e.value as List;
          final flat = list[0] as List;
          final points = [
            for (var i = 0; i + 1 < flat.length; i += 2)
              LatLng((flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()),
          ];
          if (points.length < 2) continue;
          final tags = {
            for (final t in (list[1] as Map).entries) '${t.key}': '${t.value}',
          };
          ways[id] = RawWay(id, points, tags);
        } catch (_) {
          // one bad way does not spoil the rest
        }
      }
      final fetched = <String, int>{};
      final cells = <String, List<int>>{};
      for (final e in (json['cells'] as Map<String, dynamic>).entries) {
        try {
          final list = e.value as List;
          final ids = [for (final i in list[1] as List) i as int];
          if (ids.any((i) => !ways.containsKey(i))) continue; // incomplete: load again
          fetched[e.key] = list[0] as int;
          cells[e.key] = ids;
        } catch (_) {}
      }
      _ways.addAll(ways);
      _fetched.addAll(fetched);
      _cells.addAll(cells);
    } catch (_) {
      _fetched.clear();
      _cells.clear();
      _ways.clear();
    }
  }

  DateTime? fetchedAt(String cell) {
    final t = _fetched[cell];
    return t == null ? null : DateTime.fromMillisecondsSinceEpoch(t);
  }

  /// Takes freshly loaded roads for [cells]; they replace what was saved there.
  void put(Iterable<String> cells, List<RawWay> loaded, DateTime now) {
    for (final cell in cells) {
      final ids = <int>[];
      for (final raw in loaded) {
        final way = raw.toWay();
        if (WayCells.touches(way, cell)) {
          ids.add(raw.id);
          _ways[raw.id] = raw;
          _built.remove(raw.id);
        }
      }
      _cells[cell] = ids;
      _fetched[cell] = now.millisecondsSinceEpoch;
    }
    _collect();
  }

  /// The roads of the cells (each once).
  List<SpeedWay> waysIn(Iterable<String> cells) {
    final ids = <int>{for (final c in cells) ...?_cells[c]};
    return [for (final id in ids) if (_ways[id] != null) _built[id] ??= _ways[id]!.toWay()];
  }

  void _collect() {
    final used = {for (final ids in _cells.values) ...ids};
    _ways.removeWhere((id, _) => !used.contains(id));
    _built.removeWhere((id, _) => !used.contains(id));
  }

  String _encode() => jsonEncode({
        'v': 1,
        'cells': {for (final e in _cells.entries) e.key: [_fetched[e.key], e.value]},
        'ways': {
          for (final w in _ways.values)
            '${w.id}': [
              [for (final p in w.points) ...[_r(p.latitude), _r(p.longitude)]],
              w.tags,
            ],
        },
      });

  static double _r(double v) => (v * 1e6).round() / 1e6;

  /// Writes everything down; the oldest cells go first if it gets too big.
  Future<void> save() async {
    final file = this.file;
    if (file == null) return;
    try {
      var text = _encode();
      while (text.length > limit && _cells.isNotEmpty) {
        final oldest = (_fetched.entries.toList()..sort((a, b) => a.value.compareTo(b.value)))
            .take((_cells.length / 10).ceil());
        for (final e in oldest) {
          _cells.remove(e.key);
          _fetched.remove(e.key);
        }
        _collect();
        text = _encode();
      }
      await file.write(text);
    } catch (_) {
      // saving is a bonus; driving goes on
    }
  }

  /// How many cells are saved (for tests).
  int get cellCount => _cells.length;
}
