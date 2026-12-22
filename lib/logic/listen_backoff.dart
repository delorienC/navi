/// The pause before listening starts again after a failure: it grows, so a
/// recogniser that cannot work (no offline pack, no network) never makes the
/// phone beep or work in a tight loop.
class ListenBackoff {
  static const steps = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  /// After a normal end of a listening (a sentence, a pause) it goes on soon.
  static const afterNormalEnd = Duration(milliseconds: 150);

  /// Nobody spoke: go on at once, else words said in the gap are lost (the
  /// beeps are muted, so this costs no sound).
  static const afterQuiet = afterNormalEnd;

  /// How long one listening waits for words before it ends by itself.
  static const pauseFor = Duration(seconds: 10);

  int _failures = 0;

  /// The pause for the next failure; the last step stays.
  Duration failed() {
    final i = _failures < steps.length ? _failures : steps.length - 1;
    _failures++;
    return steps[i];
  }

  int get failures => _failures;

  /// Something was recognised (or listening ended normally): start over.
  void reset() => _failures = 0;
}
