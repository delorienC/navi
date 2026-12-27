import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'error_trace.dart';

/// Puts the road pack that came with the app on the phone as a file, once per
/// version of the data.
class RoadPackFile {
  static final instance = RoadPackFile();
  static const asset = 'assets/roads/hessen.roads';

  /// Changes with every new pack, so an old copy is replaced.
  /// A build with other data names it: --dart-define=ROAD_PACK=…
  static const version = String.fromEnvironment('ROAD_PACK', defaultValue: '2026-12-23c');

  Future<String?>? _path;

  /// Where the file is; null if it could not be written.
  Future<String?> get path => _path ??= _copy();

  static Future<String?> _copy() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/roads-$version.pack');
      if (await file.exists()) return file.path;
      final ByteData data;
      try {
        data = await rootBundle.load(asset);
      } catch (_) {
        return await _older(dir); // this app comes without one
      }
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      await tmp.rename(file.path); // a broken copy is never taken for the file
      rootBundle.evict(asset);
      await for (final old in dir.list()) {
        final name = old.uri.pathSegments.last;
        if (old is File && name.startsWith('roads-') && name.endsWith('.pack') && old.path != file.path) {
          await old.delete();
        }
      }
      return file.path;
    } catch (e) {
      ErrorTrace.note('road file copy', e);
      return null; // the servers are asked as before
    }
  }

  /// What an app before this one brought: better than nothing.
  static Future<String?> _older(Directory dir) async {
    await for (final old in dir.list()) {
      final name = old.uri.pathSegments.last;
      if (old is File && name.startsWith('roads-') && name.endsWith('.pack')) return old.path;
    }
    return null;
  }
}
