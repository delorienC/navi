import 'dart:convert';

import 'way_store.dart';

/// What the driver and the camera marked, as it was saved before it was forgotten.
class SignsSaved {
  final DateTime at;
  final List<String> limit, length, trails, gates, works, signs;

  const SignsSaved({
    required this.at,
    this.limit = const [],
    this.length = const [],
    this.trails = const [],
    this.gates = const [],
    this.works = const [],
    this.signs = const [],
  });

  bool get isEmpty => [limit, length, trails, gates, works, signs].every((l) => l.isEmpty);

  /// Both, this one first: forgetting twice loses nothing.
  SignsSaved and(SignsSaved newer) => SignsSaved(
    at: newer.at,
    limit: newer.limit.isEmpty ? limit : newer.limit,
    length: newer.limit.isEmpty ? length : newer.length,
    trails: {...trails, ...newer.trails}.toList(),
    gates: {...gates, ...newer.gates}.toList(),
    works: {...works, ...newer.works}.toList(),
    signs: {...signs, ...newer.signs}.toList(),
  );

  String encode() => jsonEncode({
    'version': 1,
    'at': at.millisecondsSinceEpoch,
    'limit': limit,
    'length': length,
    'trails': trails,
    'gates': gates,
    'works': works,
    'signs': signs,
  });

  static SignsSaved decode(String text) {
    final m = jsonDecode(text) as Map<String, dynamic>;
    if (m['version'] != 1) throw const FormatException();
    List<String> list(String key) => (m[key] as List).cast<String>().toList();
    return SignsSaved(
      at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
      limit: list('limit'),
      length: list('length'),
      trails: list('trails'),
      gates: list('gates'),
      works: list('works'),
      signs: list('signs'),
    );
  }
}

/// The one backup on the phone, in the app's own storage. It tells where the driver was:
/// Navi never sends it. Android puts it
/// into no cloud backup; an iPhone may, as with all that is marked.
class SignsBackup {
  static const _name = 'signs.json', _asideName = 'signs_unreadable.json';

  final WayDir _dir;
  SignsBackup({WayDir? dir}) : _dir = dir ?? DiskWayDir(folder: 'signs_backup');

  /// Null if there is none. Throws if it cannot be read.
  Future<SignsSaved?> read() async {
    final text = await _dir.read(_name);
    return text == null ? null : SignsSaved.decode(text);
  }

  /// Adds [saved] to the backup and reads it again: throws unless it is safe. A backup that
  /// cannot be read is put aside, so that it does not stand in the way.
  Future<void> add(SignsSaved saved) async {
    final old = await _dir.read(_name);
    var all = saved;
    if (old != null) {
      try {
        all = SignsSaved.decode(old).and(saved);
      } catch (_) {
        await _dir.write(_asideName, old);
      }
    }
    final text = all.encode();
    await _dir.write(_name, text);
    if (await _dir.read(_name) != text) throw const FormatException();
  }

  Future<void> delete() => _dir.delete(_name);
}
