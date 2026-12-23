import '../road_pack.dart';
import '../way_store.dart';

/// Several road files used as one. A cell comes from the first file that knows
/// it, so the newest goes first; cells on a border are alike in both states.
class RoadPacks implements RoadCells {
  final List<RoadPack> packs;
  RoadPacks(this.packs);

  /// Null if none of the [paths] is a road file.
  static RoadPacks? open(Iterable<String> paths) {
    final packs = [for (final p in paths) ?RoadPack.open(p)];
    if (packs.isEmpty) return null;
    packs.sort((a, b) => b.date.compareTo(a.date));
    return RoadPacks(packs);
  }

  /// The file that knows the cell [key], null if none does.
  RoadPack? packFor(String key) {
    for (final p in packs) {
      if (p.has(key)) return p;
    }
    return null;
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
