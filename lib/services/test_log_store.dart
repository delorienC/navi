import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Where the test log is written: one text file per run of the app.
abstract class TestLogStore {
  Future<void> append(String file, String text);
  Future<List<String>> files();
  Future<void> delete(String file);
}

/// Android: the app's own folder on the shared storage, which other apps
/// cannot read but a computer with debugging allowed can (no root, no debug
/// version needed). iOS: the app's own support folder. Never sent anywhere.
class DiskTestLogStore implements TestLogStore {
  Directory? _dir;

  Future<Directory> _open() async {
    if (_dir != null) return _dir!;
    final shared = defaultTargetPlatform == TargetPlatform.android ? await getExternalStorageDirectory() : null;
    final base = shared ?? await getApplicationSupportDirectory();
    return _dir = await Directory('${base.path}/testlog').create(recursive: true);
  }

  @override
  Future<void> append(String file, String text) async =>
      File('${(await _open()).path}/$file').writeAsString(text, mode: FileMode.append, flush: true);

  @override
  Future<List<String>> files() async => [
        await for (final f in (await _open()).list())
          if (f is File) f.uri.pathSegments.last,
      ]..sort();

  @override
  Future<void> delete(String file) async => File('${(await _open()).path}/$file').delete();
}
