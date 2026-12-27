part of 'speed_watch.dart';

/// "Tempo 80 für 2 Kilometer": the own limit holds only so far. The way is
/// counted from fix to fix; at the end the limit ends without any notice.
extension SpeedWatchLength on SpeedWatch {
  /// The progress is saved this often (m), for a restart of the app.
  static const saveEvery = 50.0;

  /// Metres the limit in force still holds; null without a length.
  double? get limitLeft {
    final length = _length;
    if (length == null || !own.active || !own.holds) return null;
    return math.max(0, length - _limitDriven);
  }

  double get _limitDriven => _odometer - _limitFrom;

  /// The limit just set holds [meters] from its beginning; [since] metres of
  /// the way driven with it before do not count.
  void setLength(int meters, {double since = 0}) {
    if (!own.active) return;
    _length = meters + since.round();
    _trail?.length = _length;
    _saveLength();
    _onChange();
  }

  /// The metres driven with the own limit in force.
  double get limitDriven => own.active ? _limitDriven : 0;

  /// The length as it is now, for "zurück".
  ({int? length, double from}) get lengthState => (length: _length, from: _limitFrom);

  void restoreLength(({int? length, double from}) before) {
    _length = before.length;
    _limitFrom = before.from;
    _trail?.length = _length;
    _length == null ? _forgetLength() : _saveLength();
    _onChange();
  }

  void _forgetLength() {
    _length = null;
    unawaited(_storage.clearLimitLength());
  }

  /// A remembered stretch or a saved limit: its length with [driven] behind.
  void _takeLength(int? length, [double driven = 0]) {
    _length = length;
    _limitFrom = _odometer - driven;
  }

  Future<void> _restoreLength(int sign) async {
    final saved = await _storage.limitLength();
    if (saved == null || saved.sign != sign || own.sign != sign) return;
    _takeLength(saved.length, saved.driven);
    _lastFix = saved.at; // the way since then counts at the next fix
    _onChange();
  }

  /// One fix; true if the limit reached its end.
  bool _countLength(LatLng pos, double speedMs) {
    final last = _lastFix;
    if (last != null && speedMs < 1) return false; // standing: the GPS wanders
    _lastFix = pos;
    if (last != null) _odometer += distanceMeters(last, pos);
    final length = _length;
    if (length == null || !own.active) return false;
    if (_limitDriven < length) {
      if ((_odometer - _savedAt).abs() >= saveEvery) _saveLength();
      return false;
    }
    _forgetLength(); // the stretch keeps it for the next pass
    _turnEnds(pos, notice: false);
    return true;
  }

  void _saveLength() {
    final sign = own.sign, length = _length, at = _pos;
    if (sign == null || length == null || at == null) return;
    _savedAt = _odometer;
    unawaited(_storage.setLimitLength(sign, length, _limitDriven, at));
  }
}
