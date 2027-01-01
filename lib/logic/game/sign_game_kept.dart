part of 'sign_game.dart';

/// Forgetting all signs and bringing them back, see SignsReset.
extension SignGameKept on SignGame {
  /// The signs as they are on the phone.
  Future<List<String>> savedSigns() async {
    await load();
    await _saving;
    return (await _storage.game()).signs;
  }

  /// All signs go, the points stay.
  Future<void> forgetAll() async {
    await load();
    _signs.clear();
    _runs.clear();
    _fresh.clear();
    _unscored.clear();
    _kept();
    await _saving;
  }

  /// Puts [saved] signs back, where the same one is not known by now.
  Future<void> bringBack(List<String> saved) async {
    await load();
    final back = <RoadSign>[];
    for (final s in saved.map(RoadSign.decode).nonNulls) {
      bool same(RoadSign x) => x.kind == s.kind && x.isAt(s.at, s.bearing, within: SignGame.sameWithin);
      if (_signs.any(same) || back.any(same)) continue;
      back.add(RoadSign(id: _nextId++, kind: s.kind, at: s.at, bearing: s.bearing, length: s.length));
    }
    _signs.insertAll(0, back);
    _kept();
    await _saving;
  }
}
