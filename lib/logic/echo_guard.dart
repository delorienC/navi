/// Keeps the microphone from taking Navi's own voice for a command. While an
/// announcement is spoken, and a moment after, sentences heard are dropped.
/// The end of the speech is estimated from the text, because the voice gives
/// no safe signal on both platforms.
class EchoGuard {
  /// Time per character of speech, a little slow to be safe.
  static const perChar = Duration(milliseconds: 90);

  /// Extra time after the speech: the recogniser delivers a sentence late.
  static const grace = Duration(milliseconds: 2500);

  final DateTime Function() _now;
  DateTime? _until;

  EchoGuard([DateTime Function()? now]) : _now = now ?? DateTime.now;

  /// Navi starts to speak [text].
  void spoke(String text) {
    final end = _now().add(perChar * text.length).add(grace);
    if (_until == null || end.isAfter(_until!)) _until = end;
  }

  /// True while a sentence heard now may be Navi's own voice.
  bool get muted => _until != null && _now().isBefore(_until!);
}
