/// What the driver can say while the microphone mode is on.
sealed class VoiceCommand {
  const VoiceCommand();
}

/// "Tempolimit 50": own speed limit.
class SetLimit extends VoiceCommand {
  final int kmh;
  const SetLimit(this.kmh);
  @override
  bool operator ==(Object other) => other is SetLimit && other.kmh == kmh;
  @override
  int get hashCode => Object.hash('limit', kmh);
  @override
  String toString() => 'SetLimit($kmh)';
}

/// "Tempolimit Ende" / "Tempolimit aufgehoben".
class LiftLimit extends VoiceCommand {
  const LiftLimit();
  @override
  String toString() => 'LiftLimit';
}

/// "Baustelle 70", or "Baustelle" without a limit.
class StartRoadworks extends VoiceCommand {
  final int? kmh;
  const StartRoadworks([this.kmh]);
  @override
  bool operator ==(Object other) => other is StartRoadworks && other.kmh == kmh;
  @override
  int get hashCode => Object.hash('works', kmh);
  @override
  String toString() => 'StartRoadworks($kmh)';
}

/// "Baustelle Ende".
class EndRoadworks extends VoiceCommand {
  const EndRoadworks();
  @override
  String toString() => 'EndRoadworks';
}

/// "Sperre".
class ReportClosure extends VoiceCommand {
  const ReportClosure();
  @override
  String toString() => 'ReportClosure';
}

/// "Stau".
class ReportJam extends VoiceCommand {
  const ReportJam();
  @override
  String toString() => 'ReportJam';
}

/// "zurück": undo the last input.
class UndoLast extends VoiceCommand {
  const UndoLast();
  @override
  String toString() => 'UndoLast';
}

const _units = {
  'ein': 1, 'eins': 1, 'zwei': 2, 'drei': 3, 'vier': 4, 'fünf': 5, 'sechs': 6,
  'sieben': 7, 'acht': 8, 'neun': 9,
};
const _teens = {
  'zehn': 10, 'elf': 11, 'zwölf': 12, 'dreizehn': 13, 'vierzehn': 14, 'fünfzehn': 15,
  'sechzehn': 16, 'siebzehn': 17, 'achtzehn': 18, 'neunzehn': 19,
};
const _tens = {
  'zwanzig': 20, 'dreißig': 30, 'vierzig': 40, 'fünfzig': 50, 'sechzig': 60, 'siebzig': 70,
  'achtzig': 80, 'neunzig': 90,
};

/// A German number word up to 199 ("fünfzig", "einhundertdreißig",
/// "hundert zehn" is handled by the caller), or null.
int? _wordNumber(String w) {
  var word = w.replaceAll('ß', 'ss');
  var base = 0;
  for (final prefix in const ['einhundert', 'hundert']) {
    if (word.startsWith(prefix)) {
      base = 100;
      word = word.substring(prefix.length);
      break;
    }
  }
  if (word.isEmpty) return base == 0 ? null : base;
  if (word.startsWith('und')) return null;
  final rest = _below100(word);
  return rest == null ? null : base + rest;
}

int? _below100(String word) {
  String fix(String s) => s.replaceAll('ß', 'ss');
  for (final e in {..._teens, ..._tens}.entries) {
    if (fix(e.key) == word) return e.value;
  }
  for (final e in _units.entries) {
    if (e.key == word) return e.value;
  }
  // "einundzwanzig": unit + "und" + ten
  final i = word.indexOf('und');
  if (i > 0) {
    final u = _units[word.substring(0, i)];
    final t = _below100(word.substring(i + 3));
    if (u != null && t != null && t >= 20) return u + t;
  }
  return null;
}

/// The number at the start of [words] and how many words it used, or null.
({int value, int used})? _number(List<String> words) {
  if (words.isEmpty) return null;
  final first = words.first;
  final digits = int.tryParse(first);
  if (digits != null) return (value: digits, used: 1);
  if (first == 'hundert' || first == 'einhundert') {
    if (words.length > 1) {
      final tail = _wordNumber(words[1]);
      if (tail != null && tail < 100) return (value: 100 + tail, used: 2);
    }
    return (value: 100, used: 1);
  }
  final v = _wordNumber(first);
  return v == null ? null : (value: v, used: 1);
}

const _limitWords = {'tempolimit', 'tempo', 'limit', 'geschwindigkeit', 'tempobegrenzung'};
const _worksWords = {'baustelle', 'baustellen'};
const _endWords = {'ende', 'aufgehoben', 'aufheben', 'aufhebung', 'vorbei', 'beendet', 'beenden'};

bool _validKmh(int v) => v >= 10 && v <= 130 && v % 10 == 0;

/// Turns what the speech recognition heard into a command. Only a phrase
/// that begins with a keyword counts, anything else gives null. Digits and
/// number words work, so do the usual misheard forms ("Tempo Limit").
VoiceCommand? parseVoiceCommand(String heard) {
  var text = heard.toLowerCase().replaceAll(RegExp(r'[.,!?;:]'), ' ').replaceAll('-', ' ');
  text = text.replaceAll('tempo limit', 'tempolimit').replaceAll('km/h', ' ').replaceAll('kmh', ' ');
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return null;
  // Leading filler the recognizer may add.
  final head = words.first;
  final rest = words.sublist(1);
  if (_limitWords.contains(head)) return _limit(rest);
  if (_worksWords.contains(head)) return _works(rest);
  if (rest.isNotEmpty) return null; // "stau" must stand alone
  return switch (head) {
    'sperre' || 'sperrung' || 'straßensperre' => const ReportClosure(),
    'stau' || 'stauende' => const ReportJam(),
    'zurück' || 'rückgängig' => const UndoLast(),
    _ => null,
  };
}

VoiceCommand? _limit(List<String> rest) {
  if (rest.isEmpty) return null;
  if (_endWords.contains(rest.first) && rest.length == 1) return const LiftLimit();
  final n = _number(rest);
  if (n == null || n.used != rest.length || !_validKmh(n.value)) return null;
  return SetLimit(n.value);
}

VoiceCommand? _works(List<String> rest) {
  if (rest.isEmpty) return const StartRoadworks();
  if (_endWords.contains(rest.first) && rest.length == 1) return const EndRoadworks();
  final n = _number(rest);
  if (n == null || n.used != rest.length || !_validKmh(n.value)) return null;
  return StartRoadworks(n.value);
}
