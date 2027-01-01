import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// The folder from which a computer with debugging allowed can fetch photos of signs.
/// Android from 11 on only: before, other apps could read it. Nothing is ever sent.
class TrainingFolder {
  /// Also left out of the move to a new phone, see data_extraction_rules.xml.
  static const name = 'training';
  static const _closedSince = 30;
  static const _channel = MethodChannel('navi/device');

  /// Files carry this date: when they were made would tell when the car was there.
  static final _noDate = DateTime.utc(2000);

  final Future<Directory?> Function() _shared;
  TrainingFolder({Future<Directory?> Function()? shared}) : _shared = shared ?? getExternalStorageDirectory;

  /// Whether this phone has such a folder that other apps cannot read.
  static Future<bool> possible() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return (await _channel.invokeMethod<int>('sdk') ?? 0) >= _closedSince;
    } catch (_) {
      return false; // unknown counts as old
    }
  }

  Future<Directory?> _open() async {
    if (!await possible()) return null;
    final base = await _shared();
    return base == null ? null : Directory('${base.path}/$name');
  }

  /// Makes the folder hold exactly [texts] and [pictures], by file name. A picture that is
  /// there already is not read again. Nothing at all: the folder goes.
  Future<void> hold(Map<String, String> texts, Map<String, Future<Uint8List?> Function()> pictures) async {
    final folder = await _open();
    if (folder == null) return;
    final there = <String>{};
    if (await folder.exists()) {
      await for (final f in folder.list()) {
        final file = f.uri.pathSegments.last;
        if (texts.containsKey(file) || pictures.containsKey(file)) {
          there.add(file);
        } else {
          await f.delete();
        }
      }
      if (texts.isEmpty && pictures.isEmpty) await folder.delete();
    }
    if (texts.isEmpty && pictures.isEmpty) return;
    await folder.create(recursive: true);
    for (final MapEntry(key: file, value: read) in pictures.entries) {
      if (there.contains(file)) continue;
      final bytes = await read();
      if (bytes != null) await _write(File('${folder.path}/$file'), bytes);
    }
    for (final MapEntry(key: file, value: text) in texts.entries) {
      final f = File('${folder.path}/$file');
      if (there.contains(file) && await f.readAsString() == text) continue;
      await _write(f, utf8.encode(text));
    }
  }

  static Future<void> _write(File file, Uint8List bytes) async {
    // Half a file, after a crash, has another name: it goes the next time.
    final part = await File('${file.path}.part').writeAsBytes(bytes, flush: true);
    await part.setLastModified(_noDate);
    await part.rename(file.path);
  }
}
