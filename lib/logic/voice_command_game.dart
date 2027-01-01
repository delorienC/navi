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

  /// "Vorfahrt" ... "Vorfahrt achten": the rest of the name makes it another
  /// sign. The lights stay lights, whatever follows.
  bool completes(ReportSigns first) {
    final n = first.kinds.length;
    return kinds.length == n &&
        first.kinds.last != SignKind.trafficLightHere &&
        first.kinds.last != kinds.last &&
        first.kinds.take(n - 1).every(kinds.contains);
  }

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

  /// "Ampel gibt es nicht": also the one of the map is wrong.
  final bool absent;
  const RemoveSign(this.kind, {this.absent = false});

  /// "Vorfahrt" may also mean the priority road.
  Set<SignKind> get matches => kind == SignKind.priority ? {kind, SignKind.priorityRoad} : {kind};

  /// Meant if none of [matches] is there: "Ampel weg" takes the warning sign.
  Set<SignKind> get otherwise => kind == SignKind.trafficLightHere ? {SignKind.trafficLight} : const {};
  @override
  bool operator ==(Object other) => other is RemoveSign && other.kind == kind && other.absent == absent;
  @override
  int get hashCode => Object.hash('remove', kind, absent);
  @override
  String toString() => absent ? 'RemoveSign(${kind.name}, absent)' : 'RemoveSign(${kind.name})';
}

/// "Schild löschen" without a name: the old sign the car passed last.
class RemoveAnySign extends RemoveSign {
  const RemoveAnySign() : super(SignKind.stop);
  @override
  Set<SignKind> get matches => {...SignKind.values};
  @override
  Set<SignKind> get otherwise => const {};
  @override
  bool operator ==(Object other) => other is RemoveAnySign;
  @override
  int get hashCode => 'remove any sign'.hashCode;
  @override
  String toString() => 'RemoveAnySign';
}

/// The words that mark a sign, folded like the heard words
/// ("Verkehrsschild" becomes "verkehrschild").
/// A mark with a dot came from a compound ("Stoppschild"): it belongs to the
/// name before it only.
const _signMarks = {'schild', 'schilder', 'verkehrschild', 'verkehrschilder', 'schild.'};

/// Little words that may stand beside a name without "Schild"; more is
/// talk ("da ist ein Kreisverkehr").
const _bareFiller = {'hier', 'bitte', 'jetzt', 'und'};
const _removeWords = {'loschen', 'weg', 'entfernen', 'geloscht'};

/// "Ampel gibt es (hier) nicht (mehr)", "(hier ist) keine Ampel".
final _absentEnd = RegExp(
  r"^(?:die |der |den |das )?(.+?) (?:gibt es|gibts|gibt's|existiert|ist)(?: hier| da)* (?:gar )?nicht(?: mehr)?(?: da)?$",
);
final _absentStart = RegExp(
  r"^(?:hier |da )*(?:(?:gibt es|gibts|gibt's|ist|steht) )?(?:hier |da )*(?:kein|keine|keinen) (.+?)(?: mehr| hier| da)*$",
);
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
  final words = [
    for (final w in _splitSigns(_words(heard)))
      if (!_signFiller.contains(w)) w,
  ];
  return words.length == 1 && _signMarks.contains(words.first);
}

/// [words] as nothing but sign names, else null. [plain]: nothing said "Schild",
/// so only a few little words may stand beside them.
List<SignKind>? _signList(List<String> words, {bool plain = false}) {
  final kinds = _signsFrom(words, 0, plain ? _bareFiller : _signFiller);
  return kinds == null || kinds.isEmpty ? null : {...kinds}.toList();
}

/// The longest name first; a shorter one if the rest makes no sense then:
/// "Kurve, rechts vor links" is no "Kurve rechts".
List<SignKind>? _signsFrom(List<String> words, int i, Set<String> filler) {
  if (i == words.length) return const [];
  for (final n in _signNames) {
    if (i + n.words.length > words.length) continue;
    if ([for (var j = 0; j < n.words.length; j++) _isWord(words[i + j], n.words[j])].contains(false)) continue;
    final rest = _signsFrom(words, i + n.words.length, filler);
    if (rest != null) return [n.kind, ...rest];
  }
  return filler.contains(words[i]) ? _signsFrom(words, i + 1, filler) : null;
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
      (words[i] == 'ampel' || words[i] == 'ampeln') && warning(i)
          ? 'ampelwarnung'
          : words[i] == 'stau' && warning(i)
          ? 'staugefahr'
          : words[i], // "Schild Stau"
  ];
}

VoiceCommand? _gameCommand(List<String> heard) {
  final mode = _gameMode(heard);
  if (mode != null) return mode;
  var words = _plainEnds(_markLights(_splitSigns(_splitEnds(heard))));
  final marked = words.any(_signMarks.contains);
  final correction = words.isNotEmpty && words.first == 'korrektur';
  words = [
    for (final w in words)
      if (!_signMarks.contains(w)) w,
  ];
  if (correction) words = words.sublist(1);
  while (words.isNotEmpty && _signFiller.contains(words.last)) {
    words = words.sublist(0, words.length - 1);
  }
  final gone = _absentEnd.firstMatch(words.join(' ')) ?? _absentStart.firstMatch(words.join(' '));
  if (gone != null) {
    final limit = RegExp(r'^(?:tempo|tempolimit) (\d+)$').firstMatch(gone[1]!);
    if (limit != null) return _removeLimit([limit[1]!, 'weg']); // "kein Tempo 50"
    final kinds = _signList(gone[1]!.split(' '));
    return kinds?.length == 1 ? RemoveSign(kinds!.first, absent: true) : null;
  }
  if (words.isNotEmpty && _removeWords.contains(words.last)) {
    final named = words.sublist(0, words.length - 1);
    if (marked && named.every(_signFiller.contains)) return const RemoveAnySign();
    final kinds = _signList(named);
    return kinds?.length == 1 ? RemoveSign(kinds!.first) : null;
  }
  if (!correction && _isDisplayWithValue(words)) return const ReportSigns([SignKind.digitalSign]);
  final kinds = _signList(words);
  if (kinds == null || (correction && !marked && !kinds.every((k) => k.bare))) return null;
  if (!marked && kinds.any((k) => k != SignKind.digitalSign) && _signList(words, plain: true) == null) return null;
  return ReportSigns(kinds);
}

/// Signs that have one for their end, as the words the end is named with.
final _endable = {
  for (final n in _signNames)
    if (n.words.length == 2 && n.words.last == 'ende') n.words.first,
};

/// "Autobahnende" -> "autobahn", "ende"; "Ende der Autobahn" and "Aufhebung der
/// Autobahn" -> "ende", "autobahn".
List<String> _splitEnds(List<String> words) => [
  for (final (i, w) in words.indexed)
    if (!(i > 0 && const {'der', 'des', 'von'}.contains(w) && const {'ende', 'aufhebung'}.contains(words[i - 1])))
      ..._splitEnd(w),
];

List<String> _splitEnd(String word) {
  if (word == 'aufhebung') return const ['ende'];
  if (!word.endsWith('ende')) return [word];
  final name = word.substring(0, word.length - 4);
  for (final n in _endable) {
    if (_isWord(name, n)) return [n, 'ende'];
  }
  return [word];
}

/// "Überholverbot aufgehoben", "Überholverbot zu Ende": said for "Ende".
List<String> _plainEnds(List<String> words) => [
  for (var i = 0; i < words.length; i++)
    if (!(words[i] == 'zu' && i + 1 < words.length && words[i + 1] == 'ende'))
      const {'aufgehoben', 'beendet'}.contains(words[i]) ? 'ende' : words[i],
];

/// "Digitale Anzeige Tempo 80": what the display shows changes, so only its
/// place is noted and never a limit.
bool _isDisplayWithValue(List<String> words) {
  final said = [
    for (final w in words)
      if (!_signFiller.contains(w)) w,
  ];
  if (said.length < 3 || !SignKind.digitalSign.words.contains(said.take(2).join(' '))) return false;
  final values = {..._limitWords, ..._unitWords, ..._worksWords, ..._closureWords, 'stau', 'ende', 'aufgehoben'};
  return said.skip(2).every((w) => values.contains(w) || numberAt([w]) != null);
}

SetGame? _gameMode(List<String> words) {
  final text = [
    for (final w in words)
      if (!_filler.contains(w)) w,
  ].join(' ');
  if (text == 'spielen') return const SetGame(true);
  for (final name in _gameWords) {
    if (!text.startsWith(name)) continue;
    final rest = text.substring(name.length).trim();
    if (_gameOn.contains(rest)) return const SetGame(true);
    if (_gameOff.contains(rest)) return const SetGame(false);
  }
  return null;
}

/// Names that are hardly ever talk: a sentence that begins so was meant for Navi.
final _plainSignStart = RegExp(r'^(vorfahrt|uberholverbot|stop)');

/// True if a word of [words] can belong to a command of the game.
bool _hasGameWord(List<String> words) =>
    words.firstOrNull == 'ampel' ||
    _plainSignStart.hasMatch(words.firstOrNull ?? '') ||
    words.any(
      (w) =>
          w == 'korrektur' ||
          w == 'anzeige' ||
          _splitEnd(w).length > 1 ||
          w.endsWith('schild') ||
          w.endsWith('schilder') ||
          w.startsWith('spiel'),
    );
