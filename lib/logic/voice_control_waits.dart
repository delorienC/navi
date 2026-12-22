part of 'voice_control.dart';

/// The word said first, the rest after a pause: "Tempo" ... "80" and
/// "Schild" ... "Vorfahrt".
extension VoiceControlWaits on VoiceControl {
  /// "Tempo" or "Schild" alone: the rest may follow. If no number follows,
  /// the hint comes; a missing sign is not worth a word.
  void _awaitRest(String word) {
    _firstWord = word;
    _firstSpokenAt = _spokenAt;
    _waitTimer?.cancel();
    _waitTimer = Timer(VoiceControl.numberWait, () {
      _stopWait();
      _hintNumber(word);
      _changed();
    });
    _changed();
  }

  void _stopWait() {
    _waitTimer?.cancel();
    _waitTimer = null;
  }

  /// A command word of the limit without a number: say so, once in a while.
  void _hintNumber(String sentence) {
    if (!limitWordWithoutValue(sentence)) return;
    final at = _now();
    if (_lastNumberHint != null && at.difference(_lastNumberHint!) < VoiceControl.numberHintEvery) return;
    _lastNumberHint = at;
    _say(MicTexts.numberNotHeardSpoken);
    _show(MicTexts.numberNotHeardBanner);
  }
}
