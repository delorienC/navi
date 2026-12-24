part of 'voice_command.dart';

/// "Tempolimit löschen", "Tempo 50 weg": the sign is no longer there, so the
/// limit remembered here goes. "Tempolimit Ende" is the sign that lifts one.
class RemoveLimit extends VoiceCommand {
  /// Only this value, null for any.
  final int? kmh;
  const RemoveLimit([this.kmh]);
  @override
  bool operator ==(Object other) => other is RemoveLimit && other.kmh == kmh;
  @override
  int get hashCode => Object.hash('remove limit', kmh);
  @override
  String toString() => 'RemoveLimit(${kmh ?? ''})';
}

/// After the keyword; null if it is something else.
VoiceCommand? _removeLimit(List<String> all) {
  final rest = [for (final w in all) if (!_filler.contains(w) && !_unitWords.contains(w)) w];
  if (rest.isEmpty || !_removeWords.contains(rest.removeLast())) return null;
  if (rest.isEmpty) return const RemoveLimit();
  final n = _number(rest);
  if (n == null || n.used != rest.length || n.value < 10 || n.value > 130 || n.value % 10 != 0) return null;
  return RemoveLimit(n.value);
}

/// "Ortschaft löschen", "Korrektur Ortschaft Ende löschen": the border
/// remembered here is wrong and goes.
class RemoveTown extends VoiceCommand {
  /// Only the end of a town is meant.
  final bool end;
  const RemoveTown({this.end = false});
  @override
  bool operator ==(Object other) => other is RemoveTown && other.end == end;
  @override
  int get hashCode => Object.hash('remove town', end);
  @override
  String toString() => end ? 'RemoveTown(end)' : 'RemoveTown';
}

VoiceCommand? _removeTown(List<String> all) {
  final words = [for (final w in all) if (!_filler.contains(w)) w];
  if (words.firstOrNull == 'korrektur') words.removeAt(0);
  if (words.length < 2 || !_removeWords.contains(words.removeLast())) return null;
  return switch (_phrase(words)) {
    StartTown() => const RemoveTown(),
    EndTown() => const RemoveTown(end: true),
    _ => null,
  };
}

/// "Ende Ortschaft", "Ende der Ortschaft": the other way round.
VoiceCommand? _endOfTown(List<String> all) {
  final words = [for (final w in all) if (!_filler.contains(w) && w != 'der') w];
  return words.length == 2 && words.first == 'ende' && _townStart.contains(words.last) ? const EndTown() : null;
}
