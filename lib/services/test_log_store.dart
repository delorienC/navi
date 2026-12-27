import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Where the test log is written: one text file per run of the app.
abstract class TestLogStore {
  Future<void> append(String file, String text);
  Future<List<String>> files();
  Future<void> delete(String file);
}

/// Android from 11 on: the app's own folder on the shared storage, which other
/// apps cannot read but a computer with debugging allowed can (no root, no
/// debug version needed). Up to Android 10 other apps with the storage
/// permission could read that folder, so the app's internal one is used there.
/// iOS: the app's own support folder. Never sent anywhere.
class DiskTestLogStore implements TestLogStore {
  /// The first version that keeps other apps out of the shared app folder.
  static const _closedSince = 30;
  static const _channel = MethodChannel('navi/device');

  /// The app's folders (tests pass their own).
  final Future<Directory> Function() _support;
  final Future<Directory?> Function() _shared;

  DiskTestLogStore({Future<Directory> Function()? support, Future<Directory?> Function()? shared})
      : _support = support ?? getApplicationSupportDirectory,
        _shared = shared ?? getExternalStorageDirectory;

  Future<List<Directory>>? _opening;

  static Future<int?> _sdk() async {
    try {
      return await _channel.invokeMethod<int>('sdk');
    } catch (_) {
      return null; // unknown counts as old: the safe folder
    }
  }

  /// The folder to write into first, then on Android the other one, which may
  /// still hold logs.
  Future<List<Directory>> _open() => _opening ??= _find().onError<Object>((e, s) {
        _opening = null; // try again next time
        Error.throwWithStackTrace(e, s);
      });

  Future<List<Directory>> _find() async {
    final support = await _support();
    final internal = await Directory('${support.path}/testlog').create(recursive: true);
    final base = defaultTargetPlatform == TargetPlatform.android ? await _shared() : null;
    if (base == null) return [internal];
    final shared = Directory('${base.path}/testlog');
    final sdk = await _sdk();
    if (sdk != null && sdk >= _closedSince) return [await shared.create(recursive: true), internal];
    if (await shared.exists()) await _move(shared, internal, File('${support.path}/testlog-move.tmp'));
    return [internal, shared];
  }

  /// Copies, compares and only then deletes. A log that cannot be moved stays
  /// where it is, still listed and deletable.
  Future<void> _move(Directory from, Directory to, File part) async {
    await for (final old in from.list()) {
      if (old is! File) continue;
      try {
        final bytes = await old.readAsBytes();
        final target = File('${to.path}/${old.uri.pathSegments.last}');
        if (!await target.exists()) {
          await part.writeAsBytes(bytes, flush: true);
          if (!listEquals(await part.readAsBytes(), bytes)) continue;
          await part.rename(target.path); // never a half copy under the real name
        }
        if (listEquals(await target.readAsBytes(), bytes)) await old.delete();
      } on FileSystemException {
        // full disk or the like: the original stays, the next start tries again
      }
    }
    if (await part.exists()) await part.delete();
  }

  @override
  Future<void> append(String file, String text) async =>
      File('${(await _open()).first.path}/$file').writeAsString(text, mode: FileMode.append, flush: true);

  @override
  Future<List<String>> files() async {
    final names = <String>{};
    for (final dir in await _open()) {
      if (!await dir.exists()) continue;
      await for (final f in dir.list()) {
        if (f is File) names.add(f.uri.pathSegments.last);
      }
    }
    return names.toList()..sort();
  }

  @override
  Future<void> delete(String file) async {
    for (final dir in await _open()) {
      final f = File('${dir.path}/$file');
      if (await f.exists()) await f.delete();
    }
  }
}
