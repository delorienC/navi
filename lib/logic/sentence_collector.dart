/// Turns the recogniser's results into sentences. Google's recogniser (on
/// many phones and in the emulator) never marks a result as final, and it
/// adds every new word to the same text while one listening runs. So a
/// sentence is taken when the words stop changing for a moment ([settled]) or
/// the listening ends ([ended]); only the words after the last taken ones count.
class SentenceCollector {
  String _words = '';
  String _taken = '';

  /// How long the words must stay the same to count as said.
  static const settleAfter = Duration(milliseconds: 1200);

  /// A result came in. Returns the new words if the recogniser says final.
  String? result(String words, {required bool isFinal}) {
    final w = words.trim();
    if (w.isNotEmpty) _words = w;
    if (!isFinal) return null;
    final fresh = _fresh();
    _words = '';
    _taken = '';
    return fresh;
  }

  /// The words did not change for [settleAfter]: the new ones, once.
  String? settled() {
    final fresh = _fresh();
    _taken = _words;
    return fresh;
  }

  /// The listening ended: the new words not yet taken, then start over.
  String? ended() {
    final fresh = _fresh();
    _words = '';
    _taken = '';
    return fresh;
  }

  String? _fresh() {
    final rest = _taken.isNotEmpty && _words.startsWith(_taken)
        ? _words.substring(_taken.length).trim()
        : (_words == _taken ? '' : _words);
    return rest.isEmpty ? null : rest;
  }
}
