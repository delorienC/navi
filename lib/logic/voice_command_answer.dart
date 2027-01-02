part of 'voice_command.dart';

/// "Ja" or "Nein", said alone: the answer to what the camera tells or asks.
class Answer extends VoiceCommand {
  final bool yes;
  const Answer(this.yes);
  @override
  bool operator ==(Object other) => other is Answer && other.yes == yes;
  @override
  int get hashCode => Object.hash('answer', yes);
  @override
  String toString() => 'Answer($yes)';
}

/// Every word on a button of the camera's messages can be said, too.
const _yesWords = {'ja', 'richtig', 'gilt'}, _noWords = {'nein', 'falsch'};

/// "Ja", "Nein, falsch": only answer words of one kind, and no more than two.
Answer? _answer(List<String> words) {
  if (words.isEmpty || words.length > 2) return null;
  if (words.every(_yesWords.contains)) return const Answer(true);
  return words.every(_noWords.contains) ? const Answer(false) : null;
}
