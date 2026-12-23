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
