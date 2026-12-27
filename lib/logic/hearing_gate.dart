import 'voice_command.dart';

/// Says whether the driver is speaking right now. The recogniser keeps the
/// words of a finished command while one listening runs; they are over, so
/// the next words begin a new sentence with its own place on the road.
class HearingGate {
  String _words = '';
  String _done = '';

  /// A result came in: true while something new is being said.
  bool heard(String words, {required bool isFinal}) {
    _words = words;
    return words.isNotEmpty && !isFinal && words != _done;
  }

  /// [sentence] was taken. True if it was a whole command: the talk is over.
  /// "Schild" or "Tempo 80 minus" still wants its rest.
  bool taken(String? sentence) {
    if (sentence == null || parseVoiceCommand(sentence) == null) return false;
    _done = _words;
    return true;
  }

  /// The listening ended.
  void reset() => _words = _done = '';
}
