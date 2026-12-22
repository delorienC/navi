import 'package:navi/services/way_store.dart';

/// A folder of files kept in memory.
class MemoryDir implements WayDir {
  final Map<String, String> files = {};
  bool failWrites = false;
  int _n = 0;
  final Map<String, int> _order = {};

  @override
  Future<String?> read(String name) async => files[name];

  @override
  Future<void> write(String name, String text) async {
    if (failWrites) throw Exception('disk full');
    files[name] = text;
    _order[name] = ++_n;
  }

  @override
  Future<void> delete(String name) async => files.remove(name);

  @override
  Future<List<(String, int, DateTime)>> list() async => [
    for (final e in files.entries)
      (e.key, e.value.length, DateTime(2026).add(Duration(seconds: _order[e.key]!))),
  ];
}
