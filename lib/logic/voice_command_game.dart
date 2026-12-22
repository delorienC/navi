part of 'voice_command.dart';

/// "Spielemodus" / "Spielemodus aus".
class SetGame extends VoiceCommand {
  final bool on;
  const SetGame(this.on);
  @override
  bool operator ==(Object other) => other is SetGame && other.on == on;
  @override
  int get hashCode => Object.hash('game', on);
  @override
  String toString() => 'SetGame($on)';
}

/// "Stoppschild", "Schild Ampel, Vorfahrtsstraße": signs at one place.
class ReportSigns extends VoiceCommand {
  final List<SignKind> kinds;
  const ReportSigns(this.kinds);
  @override
  bool operator ==(Object other) => other is ReportSigns && '$other' == '$this';
  @override
  int get hashCode => toString().hashCode;
  @override
  String toString() => 'ReportSigns(${kinds.map((k) => k.name).join(', ')})';
}

/// "Stoppschild minus 900 Meter": further back than [maxBackMeters]. Without
/// a sign in the sentence, [alone] is true.
class TooFarBack extends VoiceCommand {
  final bool alone;
  const TooFarBack({this.alone = false});
  @override
  String toString() => 'TooFarBack($alone)';
}

/// "Korrektur, Vorfahrt löschen", "Stoppschild weg".
class RemoveSign extends VoiceCommand {
  final SignKind kind;
  const RemoveSign(this.kind);

  /// "Vorfahrt" may also mean the priority road.
  Set<SignKind> get matches => kind == SignKind.priority ? {kind, SignKind.priorityRoad} : {kind};
  @override
  bool operator ==(Object other) => other is RemoveSign && other.kind == kind;
  @override
  int get hashCode => Object.hash('remove', kind);
  @override
  String toString() => 'RemoveSign(${kind.name})';
}

/// The words that mark a sign, folded like the heard words
/// ("Verkehrsschild" becomes "verkehrschild").
const _signMarks = {'schild', 'schilder', 'verkehrschild', 'verkehrschilder'};
const _removeWords = {'loschen', 'weg', 'entfernen'};
const _signFiller = {..._filler, 'ein', 'eine', 'das', 'da', 'und', 'noch', 'auch'};
const _gameWords = {'spielemodus', 'spiele modus', 'spielmodus', 'spiel modus'};
const _gameOn = {'', 'an', 'ein', 'starten'};
const _gameOff = {'aus', 'ende', 'beenden'};

/// Spoken names, folded like the heard words; the longest first.
final List<({List<String> words, SignKind kind})> _signNames = [
  for (final kind in SignKind.values)
    for (final name in kind.words) (words: _words(name), kind: kind),
]..sort((a, b) => b.words.length.compareTo(a.words.length));

/// A word as it is, or without the letter that joins it to "-schild":
/// "Vorfahrts(schild)", "Kurven(schild)".
bool _isWord(String heard, String name) =>
    heard == name || ((heard.endsWith('s') || heard.endsWith('n')) && heard.substring(0, heard.length - 1) == name);

/// "stoppschild" -> "stopp", "schild"; "verkehrs schild" -> "schild".
List<String> _splitSigns(List<String> words) => [
      for (var i = 0; i < words.length; i++)
        if (!(const {'verkehrs', 'verkehr'}.contains(words[i]) &&
            i + 1 < words.length &&
            _signMarks.contains(words[i + 1])))
          ...switch (RegExp(r'^(.{3,}?)(schild|schilder)$').firstMatch(words[i])) {
            final m? when !_signMarks.contains(words[i]) => [m[1]!, m[2]!],
            _ => [words[i]],
          },
    ];

/// True if [heard] is only "Schild" or "Verkehrsschild": the driver says the
/// name after a pause.
bool isSignWordAlone(String heard) {
  final words = [for (final w in _splitSigns(_words(heard))) if (!_signFiller.contains(w)) w];
  return words.length == 1 && _signMarks.contains(words.first);
}

/// [words] as nothing but sign names, else null.
List<SignKind>? _signList(List<String> words) {
  final kinds = <SignKind>[];
  var i = 0;
  while (i < words.length) {
    final hit = _signNames.where((n) =>
        i + n.words.length <= words.length &&
        [for (var j = 0; j < n.words.length; j++) _isWord(words[i + j], n.words[j])].every((e) => e));
    if (hit.isNotEmpty) {
      if (!kinds.contains(hit.first.kind)) kinds.add(hit.first.kind);
      i += hit.first.words.length;
    } else if (_signFiller.contains(words[i])) {
      i++;
    } else {
      return null;
    }
  }
  return kinds.isEmpty ? null : kinds;
}

VoiceCommand? _gameCommand(List<String> heard) {
  final mode = _gameMode(heard);
  if (mode != null) return mode;
  var words = _splitSigns(heard);
  final marked = words.any(_signMarks.contains);
  final correction = words.isNotEmpty && words.first == 'korrektur';
  words = [for (final w in words) if (!_signMarks.contains(w)) w];
  if (correction) words = words.sublist(1);
  while (words.isNotEmpty && _signFiller.contains(words.last)) {
    words = words.sublist(0, words.length - 1);
  }
  if (words.isNotEmpty && _removeWords.contains(words.last)) {
    final kinds = _signList(words.sublist(0, words.length - 1));
    final ok = kinds?.length == 1 && (marked || correction || kinds!.first.bare);
    return ok ? RemoveSign(kinds!.first) : null;
  }
  if (!correction && _isDisplayWithValue(words)) return const ReportSigns([SignKind.digitalSign]);
  final kinds = _signList(words);
  if (kinds == null || (correction && !marked)) return null;
  return marked || kinds.every((k) => k.bare) ? ReportSigns(kinds) : null;
}

/// "Digitale Anzeige Tempo 80": what the display shows changes, so only its
/// place is noted and never a limit.
bool _isDisplayWithValue(List<String> words) {
  final said = [for (final w in words) if (!_signFiller.contains(w)) w];
  if (said.length < 3 || !SignKind.digitalSign.words.contains(said.take(2).join(' '))) return false;
  final values = {..._limitWords, ..._unitWords, ..._worksWords, ..._closureWords, 'stau', 'ende', 'aufgehoben'};
  return said.skip(2).every((w) => values.contains(w) || _number([w]) != null);
}

SetGame? _gameMode(List<String> words) {
  final text = [for (final w in words) if (!_filler.contains(w)) w].join(' ');
  if (text == 'spielen') return const SetGame(true);
  for (final name in _gameWords) {
    if (!text.startsWith(name)) continue;
    final rest = text.substring(name.length).trim();
    if (_gameOn.contains(rest)) return const SetGame(true);
    if (_gameOff.contains(rest)) return const SetGame(false);
  }
  return null;
}

/// True if a word of [words] can belong to a command of the game.
bool _hasGameWord(List<String> words) =>
    words.any((w) =>
        w == 'korrektur' || w == 'anzeige' || w.endsWith('schild') || w.endsWith('schilder') || w.startsWith('spiel'));
