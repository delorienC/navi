import 'dart:async';
import 'dart:isolate';
import 'dart:ui' as ui;

import '../road_data/road_library.dart';
import 'map_palette.dart';
import 'scene_maker.dart';
import 'scene_painter.dart';

/// The map drawn on the phone, from the loaded states: for where there is no
/// network. What is on a tile is collected in an isolate of its own; one tile
/// after the other is drawn, so the map keeps moving smoothly.
class OwnMap {
  static OwnMap instance = OwnMap();

  /// Twice as fine as the pictures of the map server.
  static const pixels = 512;
  static const _most = 48;

  final Future<(List<String>, List<String>)> Function() _files;
  final _drawn = <(int, int, int, bool), ui.Image?>{};
  final _waiting = <(int, int, int, bool), Completer<ui.Image?>>{};
  Future<SendPort?>? _worker;
  bool _busy = false;
  int _round = 0; // counts how often the files changed

  /// [files]: the paths of the land files and of the road files.
  OwnMap({Future<(List<String>, List<String>)> Function()? files}) : _files = files ?? _loaded;

  static Future<(List<String>, List<String>)> _loaded() async {
    final library = RoadLibrary.instance;
    return (await library.lands(), await library.paths());
  }

  /// The picture of a tile, a copy that belongs to the caller; null if no
  /// loaded state holds it. With [night] in the colours for the dark.
  Future<ui.Image?> tile(int zoom, int x, int y, {bool night = false}) async {
    final key = (zoom, x, y, night);
    if (_drawn.containsKey(key)) {
      final image = _drawn.remove(key);
      _drawn[key] = image;
      return image?.clone();
    }
    final waiting = _waiting[key] ??= Completer();
    unawaited(_run());
    return (await waiting.future)?.clone();
  }

  /// The files on the phone have changed.
  Future<void> refresh() async {
    _round++;
    final worker = _worker;
    _worker = null;
    for (final i in _drawn.values) {
      i?.dispose();
    }
    _drawn.clear();
    (await worker)?.send(null);
  }

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    while (_waiting.isNotEmpty) {
      // What was asked for last is on the screen now.
      final key = _waiting.keys.last, round = _round;
      ui.Image? image;
      try {
        final (z, x, y, night) = key;
        final scene = await _scene((z, x, y));
        if (scene != null) image = await paintScene(scene, pixels, colours: night ? MapPalette.night : MapPalette.day);
      } catch (_) {
        // a picture that cannot be painted is left out
        image = null;
      }
      if (round != _round) {
        image?.dispose();
        continue; // drawn from old files: once more
      }
      _drawn[key] = image;
      _waiting.remove(key)!.complete(image);
      if (_drawn.length > _most) {
        final oldest = _drawn.keys.first;
        // After the callers have taken their copies.
        final old = _drawn.remove(oldest);
        scheduleMicrotask(() => old?.dispose());
      }
    }
    _busy = false;
  }

  Future<MapScene?> _scene((int, int, int) key) async {
    final worker = await (_worker ??= _start());
    if (worker == null) return null;
    final answer = ReceivePort();
    worker.send((key, answer.sendPort));
    final scene = await answer.first;
    return scene as MapScene?;
  }

  Future<SendPort?> _start() async {
    final (lands, roads) = await _files();
    if (lands.isEmpty && roads.isEmpty) return null;
    final first = ReceivePort();
    await Isolate.spawn(_work, (first.sendPort, lands, roads), debugName: 'own map');
    return await first.first as SendPort;
  }

  static void _work((SendPort, List<String>, List<String>) job) {
    final (home, lands, roads) = job;
    final maker = SceneMaker.open(lands, roads);
    final asked = ReceivePort();
    home.send(asked.sendPort);
    asked.listen((message) {
      if (message == null) {
        maker.close();
        asked.close();
        return;
      }
      final ((z, x, y), to) = message as ((int, int, int), SendPort);
      MapScene? scene;
      try {
        scene = maker.make(z, x, y);
      } catch (_) {
        scene = null; // a broken file: that tile stays empty
      }
      to.send(scene);
    });
  }
}
