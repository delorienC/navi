part of 'road_reports.dart';

/// Forgetting all roadworks and bringing them back, see SignsReset.
extension RoadReportsKept on RoadReports {
  /// The roadworks as they are on the phone.
  Future<List<String>> savedWorks() async {
    await load();
    await _saving;
    return [
      for (final r in await _storage.roadReportsRaw())
        if (RoadReport.decode(r)?.blocks == false) r,
    ];
  }

  /// All roadworks go; the driver starts afresh.
  Future<void> forgetWorks() async {
    await load();
    _list.removeWhere((r) => !r.blocks);
    _save();
    _onChange();
    await _saving;
  }

  /// Puts [saved] roadworks back, where none are known by now.
  Future<void> bringBack(List<String> saved) async {
    await load();
    for (final r in saved.reversed.map(RoadReport.decode).nonNulls) {
      if (_list.any((x) => x.id == r.id) || knownWorks(r.position, r.bearing, 60) != null) continue;
      _list.insert(0, r.open ? r.left() : r);
    }
    _save();
    _onChange();
    await _saving;
  }
}
