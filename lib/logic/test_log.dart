import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/test_log_store.dart';

/// The test mode: writes down what Navi hears, understands and does on a
/// drive, with place and time, so a drive can be read again afterwards. Only
/// text, never sound. Off unless the driver switches it on; the files stay on
/// the phone until the driver deletes them.
class TestLog extends ChangeNotifier {
  /// The log of the app; the speech recognition writes into it, too.
  static TestLog instance = TestLog(DiskTestLogStore());

  static const _key = 'test_log_on';

  /// So many runs of the app are kept.
  static const maxFiles = 20;

  final TestLogStore _store;
  final DateTime Function() _now;
  bool _on = false;
  String? _file;
  Future<void> _writing = Future.value();
  Future<void>? _loaded;

  TestLog(this._store, [DateTime Function()? now]) : _now = now ?? DateTime.now;

  bool get on => _on;

  /// True if something was written that can be deleted.
  bool get hasLog => _hasLog;
  bool _hasLog = false;

  Future<void> load() => _loaded ??= () async {
        _on = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
        try {
          _hasLog = (await _store.files()).isNotEmpty;
        } catch (_) {} // no folder: nothing to delete
        notifyListeners();
      }();

  Future<void> setOn(bool on) async {
    await load();
    if (_on == on) return;
    if (!on) add('log', {'on': false});
    _on = on;
    if (on) add('log', {'on': true});
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, on);
  }

  /// Writes one line: [event] with [data]. Nothing happens while off.
  void add(String event, [Map<String, Object?> data = const {}]) {
    if (!_on) return;
    _hasLog = true;
    final at = _now();
    final line = jsonEncode({'t': at.toIso8601String(), 'e': event, ...data});
    final fresh = _file == null;
    final file = _file ??= '${at.toIso8601String().substring(0, 19).replaceAll(':', '-')}.jsonl';
    _queue(() async {
      if (fresh) await _tidy();
      await _store.append(file, '$line\n');
    });
  }

  /// The sink of [ErrorTrace]: false while off, so it is noted later.
  bool error(String where, String kind) {
    if (!_on) return false;
    add('error', {'where': where, 'kind': kind});
    return true;
  }

  Future<void> _tidy() async {
    final files = await _store.files();
    for (final f in files.take(files.length < maxFiles ? 0 : files.length - maxFiles + 1)) {
      await _store.delete(f);
    }
  }

  /// Deletes everything written so far.
  Future<void> clear() {
    _file = null;
    _hasLog = false;
    notifyListeners();
    _queue(() async {
      for (final f in await _store.files()) {
        await _store.delete(f);
      }
    });
    return _writing;
  }

  /// All that was added so far is written.
  Future<void> get written => _writing;

  /// One after the other; a full disk must not disturb the drive.
  void _queue(Future<void> Function() job) => _writing = _writing.then((_) => job()).catchError((Object _) {});
}
