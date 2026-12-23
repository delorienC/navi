import '../services/road_class.dart';

/// Knows from the drive itself that the car has left the town, for places
/// without an end sign: a motorway is never a town, and nobody drives like on
/// a country road for long inside one. It takes a while, so a wrongly matched
/// road or a short burst of speed ends nothing, and neither does "Ortschaft"
/// said a little before the sign.
class TownLeave {
  /// This far on a motorway (m) ...
  static const onMotorway = 150.0;

  /// ... or on a road for at least [fastKmh] ...
  static const onOpenRoad = 300.0;

  /// ... or this long at [fastKmh] and more, on any road.
  static const fastKmh = 80;
  static const fastFor = Duration(seconds: 10);

  double _motorway = 0;
  double _open = 0;
  DateTime? _fastSince;

  /// Surely on a motorway: a border saved beside it does not count here.
  bool get motorway => _motorway >= onMotorway;

  /// The town begins here: the road before it does not count.
  void restart() {
    _open = 0;
    _fastSince = null;
  }

  void reset() {
    restart();
    _motorway = 0;
  }

  /// One fix, [driven] metres after the last. [limit] is the value of the
  /// map, [road] the class if it is known. True if this is no town any more.
  bool update({required double driven, required double kmh, required DateTime now, RoadClass? road, int? limit}) {
    _motorway = road == RoadClass.motorway ? _motorway + driven : 0;
    _open = limit != null && limit >= fastKmh ? _open + driven : 0;
    if (kmh < fastKmh) {
      _fastSince = null;
    } else {
      _fastSince ??= now;
    }
    final since = _fastSince;
    return motorway || _open >= onOpenRoad || (since != null && now.difference(since) >= fastFor);
  }
}
