import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../error_trace.dart';
import '../own_map/own_map.dart';
import '../road_pack_file.dart';
import '../way_store.dart';
import 'road_packs.dart';

/// All road files on the phone: the states loaded later and the one that came
/// with the app.
class RoadLibrary {
  static RoadLibrary instance = RoadLibrary();

  final Future<Directory> Function() _folder;
  final Future<String?> Function() _bundled;
  Future<RoadPacks?>? _packs;

  RoadLibrary({Future<Directory> Function()? folder, Future<String?> Function()? bundled})
      : _folder = folder ?? _support,
        _bundled = bundled ?? (() => RoadPackFile.instance.path);

  /// The app's own storage: kept over updates, not in Documents.
  static Future<Directory> _support() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/states').create(recursive: true);

  Future<Directory> get folder => _folder();

  /// The loaded state files by id.
  Future<Map<String, File>> loaded() => _files('.roads');

  /// The files with land and places for the own map, by id of the state.
  Future<Map<String, File>> landFiles() => _files('.land');

  Future<Map<String, File>> _files(String ending) async {
    try {
      return {
        await for (final f in (await _folder()).list())
          if (f is File && f.path.endsWith(ending)) f.uri.pathSegments.last.replaceFirst(ending, ''): f,
      };
    } catch (e) {
      ErrorTrace.note('road file list', e);
      return {};
    }
  }

  Future<List<String>> lands() async => [for (final f in (await landFiles()).values) f.path];

  Future<String?> bundled() => _bundled();

  Future<List<String>> paths() async {
    final shipped = await _bundled();
    return [for (final f in (await loaded()).values) f.path, ?shipped];
  }

  /// The opened files; null if there is none.
  Future<RoadCells?> cells() => _packs ??= paths().then(RoadPacks.open);

  /// The files have changed: open them again next time.
  Future<void> refresh() async {
    final old = _packs;
    _packs = null;
    (await old)?.close();
    await OwnMap.instance.refresh();
  }
}
