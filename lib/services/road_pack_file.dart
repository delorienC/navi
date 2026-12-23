import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'road_pack.dart';

/// Puts the road pack that came with the app on the phone as a file, once per
/// version of the data, and opens it.
class RoadPackFile {
  static final instance = RoadPackFile();
  static const asset = 'assets/roads/hessen.roads';

  /// Changes with every new pack, so an old copy is replaced.
  static const version = '2026-12-23b';

  Future<String?>? _path;
  Future<RoadPack?>? _pack;

  /// Where the file is; null if it could not be written.
  Future<String?> get path => _path ??= _copy();

  Future<RoadPack?> get pack => _pack ??= path.then((p) => p == null ? null : RoadPack.open(p));

  static Future<String?> _copy() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/roads-$version.pack');
      if (await file.exists()) return file.path;
      final data = await rootBundle.load(asset);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      await tmp.rename(file.path); // a broken copy is never taken for the file
      rootBundle.evict(asset);
      await for (final old in dir.list()) {
        final name = old.uri.pathSegments.last;
        if (old is File && name.startsWith('roads-') && name.endsWith('.pack') && old.path != file.path) await old.delete();
      }
      return file.path;
    } catch (_) {
      return null; // the servers are asked as before
    }
  }
}
