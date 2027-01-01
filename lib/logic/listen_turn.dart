/// When the next listening may begin. The recogniser of the phone still works
/// on the last one after it said "done": it answers 0.1 to 0.3 s later, with
/// an error or a result. Whoever starts before that is turned away, and the
/// recogniser may then stay busy for a minute.
class ListenTurn {
  final DateTime Function() _now;
  ListenTurn({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// How long the answer is waited for; it does not always come.
  static const answerWithin = Duration(milliseconds: 700);

  /// The pauses after the recogniser turned a start away. It is only busy, so
  /// they stay short.
  static const busySteps = [Duration(milliseconds: 300), Duration(milliseconds: 500), Duration(seconds: 1)];

  /// From this many refusals in a row on it is stuck and has to be cleared.
  static const stuckAfter = 2;

  /// A listening this long was a real one.
  static const realFrom = Duration(seconds: 2);

  bool _answered = false;
  int _refused = 0;
  bool _cleared = false;
  DateTime? _began;

  /// Refused so often that it is a failure like any other.
  bool get failing => _refused > busySteps.length;

  /// A start. True if the recogniser is stuck and this one is only there to
  /// clear it; the one after that is a real one again.
  bool begins() {
    _answered = false;
    _began = _now();
    return _cleared = _refused >= stuckAfter && !_cleared;
  }

  /// An error or a final result came: the listening is over for the phone too.
  void answered() => _answered = true;

  /// The answer said nothing was heard. True if the phone really listened.
  bool quiet() {
    answered();
    final began = _began;
    final real = began != null && _now().difference(began) >= realFrom;
    if (real) _refused = 0;
    return real;
  }

  /// Words came in: it listens.
  void heard() => _refused = 0;

  /// A start was turned away; the pause until the next one.
  Duration refused() {
    answered();
    final i = _refused < busySteps.length ? _refused : busySteps.length - 1;
    _refused++;
    return busySteps[i];
  }

  /// The pause after "done": short if the answer is there, else as long as it
  /// is worth waiting for.
  Duration pause(Duration afterAnswer) => _answered ? afterAnswer : answerWithin;
}
