import '../road_pack.dart';
import '../way_store.dart';

/// Several road files used as one. A cell comes from the newest file that knows
/// it; cells on a border are alike in both states.
class RoadPacks implements RoadCells {
  final List<RoadPack> packs;
  RoadPacks(this.packs);

  /// Null if none of the [paths] is a road file.
  static RoadPacks? open(Iterable<String> paths) {
    final packs = [for (final p in paths) ?RoadPack.open(p)];
    return packs.isEmpty ? null : RoadPacks(packs);
  }

  /// The file that knows the cell [key], null if none does.
  RoadPack? packFor(String key) {
    final p = key.split('_');
    return at(int.parse(p[0]), int.parse(p[1]))?.$1;
  }

  /// The file that knows the cell in row [y] and column [x], and the place of
  /// the cell in it.
  (RoadPack, int)? at(int y, int x) {
    (RoadPack, int)? newest;
    for (final p in packs) {
      final i = p.find(y, x);
      if (i >= 0 && p.sound && (newest == null || p.date.compareTo(newest.$1.date) > 0)) newest = (p, i);
    }
    return newest;
  }

  bool has(String key) => packFor(key) != null;

  @override
  PackCell? cell(String key) => packFor(key)?.cell(key);

  void close() {
    for (final p in packs) {
      p.close();
    }
  }
}
