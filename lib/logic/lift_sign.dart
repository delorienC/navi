/// For how long the lifting sign stands in the place of the big limit sign
/// after the own limit ended (by voice, by a tap or by itself). The sign hides
/// itself when the time is over, so no timer is needed.
class LiftSign {
  static const shown = Duration(seconds: 5);

  final DateTime Function() _now;
  DateTime? _until;
  int _id = 0;

  LiftSign(this._now);

  /// Counts up with every ending, so a second ending shows the sign afresh.
  int get id => _id;

  bool get showing {
    final until = _until;
    return until != null && _now().isBefore(until);
  }

  void show() {
    _until = _now().add(shown);
    _id++;
  }
}
