/// One message of the camera that the driver can answer by voice: a sign it has put in
/// or one it asks about.
class SeenQuestion {
  final DateTime shown;
  final Future<void> Function() yes, no;

  /// "Yes" puts the sign in; else it is in already and stays.
  final bool enters;

  /// How many inputs there were when it came.
  final int inputs;

  /// When it went from the screen, and whether another message took its place.
  DateTime? gone;
  bool replaced = false;

  SeenQuestion(this.shown, this.inputs, {required this.yes, required this.no, required this.enters});
}

/// Which message of the camera a spoken "ja" or "nein" belongs to: the one that stood
/// there when the driver began to speak. The phone needs a moment to understand, and by
/// then the message may be gone or another one may stand there.
class SeenQuestions {
  /// Nobody reads a message and answers it sooner.
  static const readIn = Duration(seconds: 1);

  /// One word is understood within this time. A beginning of speech that lies further
  /// back belongs to other talk; then the word is taken to have begun [usually] ago.
  static const _wordWithin = Duration(seconds: 3);
  static const usually = Duration(milliseconds: 1500);

  SeenQuestion? _open, _before;

  /// Another message is on the screen, with [question] if it can be answered.
  void next(SeenQuestion? question, DateTime now) {
    ends(now, replaced: true);
    _open = question;
  }

  /// The message has gone from the screen.
  void ends(DateTime now, {bool replaced = false}) {
    final open = _open;
    if (open == null) return;
    open
      ..gone = now
      ..replaced = replaced;
    _before = open;
    _open = null;
  }

  void clear() => _open = _before = null;

  /// The message that an answer heard [now] is for, or null. It is answered with that.
  /// [speechAt] is when the driver began to speak, if known.
  SeenQuestion? take(DateTime now, DateTime? speechAt) {
    final began = speechAt != null && now.difference(speechAt) <= _wordWithin ? speechAt : now.subtract(usually);
    bool stoodAt(SeenQuestion q) => !began.isBefore(q.shown.add(readIn)) && !(q.gone?.isBefore(began) ?? false);
    final open = _open, before = _before;
    if (open != null && stoodAt(open)) {
      _open = null;
      return open;
    }
    if (before != null && stoodAt(before)) {
      _before = null;
      return before;
    }
    return null;
  }
}
