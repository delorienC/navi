import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// What a fix means for a drive that begins off the street.
enum YardStep { none, begins, ends }

/// A drive that begins in a car park, an underground garage or a yard: the map
/// does not know the ways there and the GPS sees them badly, so turns and new
/// routes would only confuse. Until the car is on the street Navi waits.
class YardStart {
  /// Faster than this (m/s) nobody drives in a car park: 25 km/h.
  static const streetSpeed = 25 / 3.6;

  /// This far (m, as the crow flies) from the start the wait is over anyway.
  static const farFrom = 150.0;

  /// Rolling on a street for this many fixes in a row counts as being on it.
  static const rolling = 3.0;
  static const fixes = 3;

  /// Where the car stands is judged only this near the start (m).
  static const _startWithin = 30.0;

  LatLng? _from;
  bool _undecided = false;
  int _onStreet = 0;

  /// The car has not reached the street yet.
  bool get waiting => _waiting;
  bool _waiting = false;

  void reset() {
    _from = null;
    _undecided = false;
    _waiting = false;
    _onStreet = 0;
  }

  void begin() {
    reset();
    _undecided = true;
  }

  /// [street] tells for a course (null: any) if the car is on a public road;
  /// null while the roads around are not known.
  YardStep feed(LatLng at, double speed, double? heading, bool? Function(double? heading) street) {
    if (!_undecided && !_waiting) return YardStep.none;
    final away = distanceMeters(_from ??= at, at);
    if (_undecided) {
      if (speed > rolling || away > _startWithin) {
        reset(); // already on its way
        return YardStep.none;
      }
      // Standing, the course of the GPS means nothing.
      final on = street(null);
      if (on == null) return YardStep.none;
      _undecided = false;
      _waiting = !on;
      return on ? YardStep.none : YardStep.begins;
    }
    _onStreet = heading != null && speed > rolling && (street(heading) ?? false) ? _onStreet + 1 : 0;
    if (speed <= streetSpeed && away < farFrom && _onStreet < fixes) return YardStep.none;
    reset();
    return YardStep.ends;
  }
}
