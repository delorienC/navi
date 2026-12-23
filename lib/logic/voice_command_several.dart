part of 'voice_command.dart';

/// Several signs on one post said in one breath: "Tempo 70, Schild
/// Überholverbot". Null if [heard] is one command or none.
///
/// Every part must be a command by itself, and the parts must be of different
/// kinds (signs, limit, town). Else the sentence stays whole: "Digitale Anzeige
/// Tempo 80" is one sign, and of "Tempo 70 Tempo 50" the last one holds.
/// "minus 50 Meter" at the end goes for all of them. The town comes first, so
/// that its 50 does not replace the limit, the signs last.
List<VoiceCommand>? severalCommands(String heard) {
  final words = heard.trim().split(RegExp(r'\s+'));
  if (words.length < 2 || words.length > _mostWords || parseVoiceCommand(heard) is ReportSigns) return null;
  final parts = _split(words, 0, {});
  if (parts == null || {for (final p in parts) _rank(p)}.length < 2) return null;
  final last = parts.last;
  final back = last is SetBack && parts.take(parts.length - 1).every((p) => p is! SetBack) ? last.meters : null;
  final out = [for (final p in parts) back == null || p is SetBack ? p : SetBack(p, back)];
  return [for (var rank = 0; rank < 3; rank++) ...out.where((p) => _rank(p) == rank)];
}

const _mostWords = 16;

/// Order of work: town, limit, signs; null for what stands alone only.
int? _rank(VoiceCommand? c) => switch (c) {
      StartTown() || EndTown() => 0,
      SetLimit() || LiftLimit() => 1,
      ReportSigns() => 2,
      SetBack(:final sign) || Lasting(:final sign) => sign == null ? null : _rank(sign),
      _ => null,
    };

/// [words] from [from] on as parts that are all commands, the longest first.
/// [dead] holds the places from which it does not work.
List<VoiceCommand>? _split(List<String> words, int from, Set<int> dead) {
  if (from == words.length) return const [];
  if (dead.contains(from)) return null;
  for (var to = words.length; to > from; to--) {
    final part = _part(words.sublist(from, to));
    if (part == null) continue;
    final rest = _split(words, to, dead);
    if (rest != null) return [part, ...rest];
  }
  dead.add(from);
  return null;
}

/// One part. The parser skips talk before "Tempo"; here it would swallow the
/// sign said before, so a limit must begin with its own word.
VoiceCommand? _part(List<String> words) {
  final command = parseVoiceCommand(words.join(' '));
  final rank = _rank(command);
  if (rank == null) return null;
  if (rank != 1) return command;
  final first = _words(words.join(' ')).where((w) => !_signFiller.contains(w)).firstOrNull;
  return _limitWords.contains(first) ? command : null;
}
