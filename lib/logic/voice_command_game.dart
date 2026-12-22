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

  /// Meant if none of [matches] is there: "Ampel weg" takes the warning sign.
  Set<SignKind> get otherwise => kind == SignKind.trafficLightHere ? {SignKind.trafficLight} : const {};
  @override
  bool operator ==(Object other) => other is RemoveSign && other.kind == kind;
  @override
  int get hashCode => Object.hash('remove', kind);
  @override
  String toString() => 'RemoveSign(${kind.name})';
}

/// The words that mark a sign, folded like the heard words
/// ("Verkehrsschild" becomes "verkehrschild").
/// A mark with a dot came from a compound ("Stoppschild"): it belongs to the
/// name before it only.
const _signMarks = {'schild', 'schilder', 'verkehrschild', 'verkehrschilder', 'schild.'};

/// Little words that may stand beside "Ampel" or "Kreisverkehr" alone; more is
/// talk ("da ist ein Kreisverkehr").
const _bareFiller = {'hier', 'bitte', 'jetzt', 'und'};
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
            final m? when !_signMarks.contains(words[i]) => [m[1]!, 'schild.'],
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

/// "ampel" is the warning sign when "Schild" stands before it ("Schild
/// Ampel") or behind it for nothing else ("Ampelschild"); else the lights
/// themselves ("Ampel, Schild Vorfahrt achten").
List<String> _markLights(List<String> words) {
  String? beside(int from, int step) {
    var i = from + step;
    while (i >= 0 && i < words.length && _signFiller.contains(words[i])) {
      i += step;
    }
    return i >= 0 && i < words.length ? words[i] : null;
  }

  bool warning(int i) {
    final before = beside(i, -1);
    if (before != 'schild.' && _signMarks.contains(before)) return true;
    var next = i + 1;
    while (next < words.length && _signFiller.contains(words[next])) {
      next++;
    }
    if (next >= words.length || !_signMarks.contains(words[next])) return false;
    final after = beside(next, 1);
    return words[next] == 'schild.' || after == null || !_signNames.any((n) => _isWord(after, n.words.first));
  }

  return [
    for (var i = 0; i < words.length; i++)
      (words[i] == 'ampel' || words[i] == 'ampeln') && warning(i) ? 'ampelwarnung' : words[i],
  ];
}

VoiceCommand? _gameCommand(List<String> heard) {
  final mode = _gameMode(heard);
  if (mode != null) return mode;
  var words = _markLights(_splitSigns(heard));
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
  if (kinds == null || (correction && !marked && !kinds.every((k) => k.bare))) return null;
  if (!marked && kinds.any((k) => k != SignKind.digitalSign)) {
    if (words.any((w) => _signFiller.contains(w) && !_bareFiller.contains(w))) return null;
  }
  // "Ampel, Vorfahrtsstraße": the lights lead, the signs at them follow.
  final led = kinds.first == SignKind.trafficLightHere;
  return marked || led || kinds.every((k) => k.bare) ? ReportSigns(kinds) : null;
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
    words.firstOrNull == 'ampel' ||
    words.any((w) =>
        w == 'korrektur' || w == 'anzeige' || w.endsWith('schild') || w.endsWith('schilder') || w.startsWith('spiel'));
