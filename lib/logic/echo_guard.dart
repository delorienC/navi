import '../services/voice_service.dart';

/// Keeps the microphone from taking Navi's own voice for a command. Only what
/// Navi can just have said is dropped: a sentence heard while or shortly after
/// an announcement, whose words all occur in that announcement. A command that
/// uses other words ("Tempolimit 50" during a turn announcement, or another
/// value right after "Tempolimit 50 gespeichert") counts at once.
/// The end of the speech is estimated from the text, because the voice gives
/// no safe signal on both platforms.
class EchoGuard {
  /// Time per character of speech, a little slow to be safe.
  static const perChar = Duration(milliseconds: 90);

  /// Extra time after the speech: the recogniser delivers a sentence late.
  static const grace = Duration(milliseconds: 1500);

  final DateTime Function() _now;
  final _recent = <({Set<String> words, DateTime until})>[];

  /// With [voice] every text it speaks is noted by itself.
  EchoGuard([DateTime Function()? now, VoiceService? voice]) : _now = now ?? DateTime.now {
    voice?.onSpoken = spoke;
  }

  static final _other = RegExp(r'[^a-z0-9]');

  /// The voice says "200 Metern", the recogniser writes "200 m".
  static const _units = {'meter': 'm', 'metern': 'm', 'kilometer': 'km', 'kilometern': 'km'};

  static Set<String> _words(String text) {
    final plain = text
        .toLowerCase()
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        .replaceAll('ß', 's')
        .replaceAllMapped(RegExp(r'(\d)(k?m)\b'), (m) => '${m[1]} ${m[2]}');
    return {
      for (final w in plain.split(RegExp(r'\s+')))
        if (w.replaceAll(_other, '') case final word when word.isNotEmpty) _units[word] ?? word,
    };
  }

  /// Navi starts to speak [text].
  void spoke(String text) {
    final now = _now();
    _recent.removeWhere((e) => !now.isBefore(e.until));
    _recent.add((words: _words(text), until: now.add(perChar * text.length).add(grace)));
  }

  /// Can [sentence], heard now, be Navi's own voice?
  bool isEcho(String sentence) {
    final now = _now();
    _recent.removeWhere((e) => !now.isBefore(e.until));
    final heard = _words(sentence);
    if (heard.isEmpty) return false;
    return _recent.any((e) => heard.every(e.words.contains));
  }
}
