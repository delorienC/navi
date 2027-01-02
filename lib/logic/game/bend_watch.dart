import 'sign_kind.dart';

/// Tells from the direction of the car when the bend a sign warns of is driven: the car
/// has turned, and goes straight on again or turns the other way.
class BendWatch {
  /// Less than this is no bend (degrees).
  static const _bend = 20.0;

  /// Turning back by more than this the next bend has begun (degrees).
  static const _back = 10.0;

  /// The road is straight where it turns less than [_steady] degrees in so many metres.
  static const _straight = 30.0, _steady = 5.0;

  /// Bends still to come, and to which side the first goes: 1 right, -1 left, 0 unknown.
  int _left;
  final int _side;

  double? _last;
  double _turned = 0; // all the way, to the right more than 0
  double _from = 0, _farthest = 0; // where the bend began, and its farthest turn
  double _mark = 0, _since = 0; // the turn and the way since it was last turning

  BendWatch._(this._left, this._side);

  /// The camera cannot tell to which side a double bend goes first.
  factory BendWatch(SignKind kind) => switch (kind) {
    SignKind.curveRight => BendWatch._(1, 1),
    SignKind.curveLeft => BendWatch._(1, -1),
    SignKind.doubleCurveRight || SignKind.doubleCurveLeft => BendWatch._(2, 0),
    _ => BendWatch._(1, 0),
  };

  /// The car has driven [metres] and now goes to [heading]; true once all is driven.
  bool drive(double metres, double? heading) {
    final last = _last;
    if (heading == null) return _left == 0;
    _last = heading;
    if (last == null) return false;
    _turned += (heading - last + 540) % 360 - 180;
    _since += metres;
    if ((_turned - _mark).abs() > _steady) {
      _mark = _turned;
      _since = 0;
    }
    if ((_turned - _from).abs() > (_farthest - _from).abs()) _farthest = _turned;
    final bend = _farthest - _from;
    final back = (_farthest - _turned).abs() >= _back, straight = _since >= _straight;
    if (!back && !straight) return _left == 0;
    if (bend.abs() >= _bend && (_side == 0 || bend.sign == _side) && _left > 0) _left--;
    _from = back ? _farthest : _turned;
    _farthest = _turned;
    return _left == 0;
  }
}
