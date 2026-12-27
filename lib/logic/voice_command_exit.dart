part of 'voice_command.dart';

/// "Tempo 60 rechts", "Ausfahrt 60": the limit is only for the exit; it holds
/// when the car takes it. [left]: "links".
class ExitLimit extends VoiceCommand {
  final int kmh;
  final bool left;
  const ExitLimit(this.kmh, {this.left = false});
  @override
  bool operator ==(Object other) => other is ExitLimit && other.kmh == kmh && other.left == left;
  @override
  int get hashCode => Object.hash('exit', kmh, left);
  @override
  String toString() => 'ExitLimit($kmh${left ? ', left' : ''})';
}

const _exitWords = {'ausfahrt', 'abfahrt'};
const _exitFiller = {..._filler, ..._unitWords, ..._limitWords, 'nach', 'an', 'der', 'die', 'bei', 'nur'};

/// Nothing else may be said: "Tempo 60 rechts vor links" is no exit.
VoiceCommand? _exitLimit(List<String> words) {
  final right = words.contains('rechts'), left = words.contains('links');
  if (right && left || !(right || left || words.any(_exitWords.contains))) return null;
  final rest = [
    for (final w in words)
      if (w != 'rechts' && w != 'links' && !_exitWords.contains(w) && !_exitFiller.contains(w)) w,
  ];
  final n = numberAt(rest);
  if (n == null || n.used != rest.length || n.value < 10 || n.value > 130 || n.value % 10 != 0) return null;
  return ExitLimit(n.value, left: left);
}
