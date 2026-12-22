part of 'speed_watch.dart';

/// Hours added to the limit just set.
extension SpeedWatchHours on SpeedWatch {
  /// The limit just set gets the hours [w]: same stretch, same beginning.
  /// Returns its value, null if no limit with a number is set.
  int? setHours(TimeWindow w) {
    final set = own.setLimit?.kmh;
    if (set == null || !own.setWindow(w)) return null;
    _trail?.window = w;
    final at = _pos;
    if (at != null) _onOwnSet?.call(at, own.setLimit!, _osm, w);
    unawaited(_save());
    _held = own.holds;
    _refresh();
    _onChange();
    return set;
  }
}
