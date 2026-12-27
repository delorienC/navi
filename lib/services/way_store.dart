import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import 'road_pack.dart';
import 'road_data/road_library.dart';
import 'speed_way.dart';
import 'way_cells.dart';

/// A road as the server sent it: the tags that matter and the geometry.
class RawWay {
  final int id;
  final List<LatLng> points;
  final Map<String, String> tags;

  /// Name and number of the road, only known from a [RoadPack].
  final String name, ref;
  RawWay(this.id, this.points, this.tags, {this.name = '', this.ref = ''});

  /// The tags the app reads; all others are not worth the space.
  static const keptTags = {
    'highway',
    'maxspeed',
    'maxspeed:forward',
    'maxspeed:backward',
    'maxspeed:conditional',
    'oneway',
    'junction',
    'zone:traffic',
    'access',
    'vehicle',
    'motor_vehicle',
  };

  SpeedWay toWay() => SpeedWay.fromTags(id, points, tags);
}

/// Roads that are on the phone already, one map cell at a time.
abstract class RoadCells {
  /// The roads of the cell [key]; null if they are not known.
  PackCell? cell(String key);
}

/// A folder of small files, one per map cell.
abstract class WayDir {
  Future<String?> read(String name);
  Future<void> write(String name, String text);
  Future<void> delete(String name);

  /// Name, size in bytes and time of writing of every file.
  Future<List<(String, int, DateTime)>> list();
}

/// A folder in the app's own storage (not in Documents; Android backup is off
/// for the app, as it holds where the driver has been).
class DiskWayDir implements WayDir {
  final String folder;
  Directory? _dir;

  DiskWayDir({this.folder = 'road_data'});

  Future<Directory> _open() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationSupportDirectory();
    return _dir = await Directory('${base.path}/$folder').create(recursive: true);
  }

  @override
  Future<String?> read(String name) async {
    final f = File('${(await _open()).path}/$name');
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> write(String name, String text) async {
    final path = '${(await _open()).path}/$name';
    final tmp = File('$path.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(path); // a broken write never destroys the old file
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _open()).path}/$name');
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<(String, int, DateTime)>> list() async {
    final out = <(String, int, DateTime)>[];
    await for (final e in (await _open()).list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      final s = await e.stat();
      out.add((e.uri.pathSegments.last, s.size, s.modified));
    }
    return out;
  }
}

/// The roads along the routes driven, saved on the phone as one small file per
/// map cell, so nothing big is ever read or written in one go. A cell counts
/// as saved only when it was loaded completely. Never throws.
class WayStore {
  static const maxBytes = 20 * 1024 * 1024;

  final WayDir? dir;
  final int limit;
  final Map<String, int> _fetched = {}; // cell -> time loaded, ms since epoch
  final Set<String> _checked = {}; // cells whose file was looked at
  final Map<String, List<RawWay>> _ways = {}; // only while in use
  final Map<int, SpeedWay> _built = {};

  /// Memory only if [dir] is null (tests).
  WayStore({this.dir, this.limit = maxBytes, this.pack});

  WayStore.onDisk() : this(dir: DiskWayDir(), pack: RoadLibrary.instance.cells);

  /// The roads that came with the app: they go before saved ones, need no
  /// server and are never asked for again.
  final Future<RoadCells?> Function()? pack;

  static String _name(String cell) => 'c_$cell.json';

  /// Reads the files of [cells] that were not looked at yet. A missing or
  /// broken file means the cell is not saved.
  Future<void> load(Iterable<String> cells) async {
    final d = dir;
    final packed = await pack?.call();
    for (final cell in cells) {
      if (_ways.containsKey(cell)) continue;
      final known = packed?.cell(cell);
      if (known != null) {
        _ways[cell] = known.ways;
        _fetched[cell] = DateTime.now().millisecondsSinceEpoch;
        continue;
      }
      if (d == null) continue;
      if (_checked.contains(cell) && !_fetched.containsKey(cell)) continue;
      try {
        final text = await d.read(_name(cell));
        if (text == null) {
          _checked.add(cell);
          continue;
        }
        final decoded = text.length > _inline ? await Isolate.run(() => _decode(text)) : _decode(text);
        if (decoded == null) {
          _checked.add(cell);
          continue;
        }
        final (t, ways) = decoded;
        _fetched[cell] = t;
        _ways[cell] = ways;
      } catch (_) {
        _fetched.remove(cell);
      }
      _checked.add(cell);
    }
  }

  /// Cells that were missing may have been saved by now: look again.
  void recheck() => _checked.removeWhere((c) => !_fetched.containsKey(c));

  DateTime? fetchedAt(String cell) {
    final t = _fetched[cell];
    return t == null ? null : DateTime.fromMillisecondsSinceEpoch(t);
  }

  /// Takes freshly loaded roads for [cells]; they replace what was saved there.
  /// One cell after the other, so no single step keeps the app busy for long.
  Future<void> put(Iterable<String> cells, List<RawWay> loaded, DateTime now) async {
    final built = [for (final raw in loaded) (raw, raw.toWay())];
    final d = dir;
    for (final cell in cells) {
      final ways = [
        for (final (raw, way) in built)
          if (WayCells.touches(way, cell)) raw,
      ];
      _ways[cell] = ways;
      _checked.add(cell);
      _fetched[cell] = now.millisecondsSinceEpoch;
      if (d == null) continue;
      try {
        final t = now.millisecondsSinceEpoch;
        final text = ways.length > 150 ? await Isolate.run(() => _encode(t, ways)) : _encode(t, ways);
        await d.write(_name(cell), text);
      } catch (_) {
        // saving is a bonus; driving goes on
      }
    }
    if (d != null) await _trim(d);
  }

  /// Longer texts are read in another isolate.
  static const _inline = 100000;

  static String _encode(int t, List<RawWay> ways) => jsonEncode({
    'v': 1,
    't': t,
    'ways': [
      for (final w in ways)
        [
          w.id,
          [
            for (final p in w.points) ...[_r(p.latitude), _r(p.longitude)],
          ],
          w.tags,
        ],
    ],
  });

  /// Time and roads of a cell file; null if it is not one of ours.
  static (int, List<RawWay>)? _decode(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    if (json['v'] != 1) return null;
    final ways = <RawWay>[];
    for (final e in json['ways'] as List) {
      try {
        final flat = e[1] as List;
        final points = [
          for (var i = 0; i + 1 < flat.length; i += 2)
            LatLng((flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()),
        ];
        if (points.length < 2) continue;
        final tags = {for (final t in (e[2] as Map).entries) '${t.key}': '${t.value}'};
        ways.add(RawWay(e[0] as int, points, tags));
      } catch (_) {
        // one bad way does not spoil the rest
      }
    }
    return (json['t'] as int, ways);
  }

  static double _r(double v) => (v * 1e6).round() / 1e6;

  /// The oldest cells go first if the files together are too big.
  Future<void> _trim(WayDir d) async {
    try {
      final files = await d.list();
      var total = files.fold<int>(0, (a, f) => a + f.$2);
      if (total <= limit) return;
      files.sort((a, b) => a.$3.compareTo(b.$3));
      for (final f in files) {
        if (total <= limit) break;
        await d.delete(f.$1);
        total -= f.$2;
        final cell = f.$1.replaceFirst('c_', '').replaceFirst('.json', '');
        _fetched.remove(cell);
        _ways.remove(cell);
      }
    } catch (_) {} // tried again after the next save
  }

  /// The roads of the cells (each once); [load] them first.
  List<SpeedWay> waysIn(Iterable<String> cells) {
    final out = <int, SpeedWay>{};
    for (final c in cells) {
      for (final raw in _ways[c] ?? const <RawWay>[]) {
        out[raw.id] ??= _built[raw.id] ??= raw.toWay();
      }
    }
    return out.values.toList();
  }

  /// The same as they were sent.
  List<RawWay> rawIn(Iterable<String> cells) => {
    for (final c in cells)
      for (final w in _ways[c] ?? const <RawWay>[]) w.id: w,
  }.values.toList();

  /// Lets go of the roads of [cells] in memory (what was saved stays).
  void release(Iterable<String> cells) {
    if (dir == null && pack == null) return; // nothing saved to read again
    for (final c in cells) {
      _ways.remove(c);
    }
    _built.clear();
  }

  /// How many cells are saved (for tests).
  int get cellCount => _fetched.length;
}
