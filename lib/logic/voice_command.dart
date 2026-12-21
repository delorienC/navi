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

/// A limit that is no sign ("Tempolimit 55"): nothing is saved, the driver is told.
class RejectedLimit extends VoiceCommand {
  const RejectedLimit();
  @override
  String toString() => 'RejectedLimit';
}

/// "zurück": undo the last input.
class UndoLast extends VoiceCommand {
  const UndoLast();
  @override
  String toString() => 'UndoLast';
}

/// Folds umlauts and "ss" so "fünf", "fuenf" and "funf" are one word.
String _fold(String w) => w
    .replaceAll('ä', 'a').replaceAll('ö', 'o').replaceAll('ü', 'u').replaceAll('ß', 's')
    .replaceAll('ae', 'a').replaceAll('oe', 'o').replaceAll('ue', 'u').replaceAll('ss', 's');

final _units = {for (final e in const {'ein': 1, 'eins': 1, 'zwei': 2, 'drei': 3, 'vier': 4, 'fünf': 5,
    'sechs': 6, 'sieben': 7, 'acht': 8, 'neun': 9}.entries) _fold(e.key): e.value};
final _tens = {for (final e in const {'zehn': 10, 'elf': 11, 'zwölf': 12, 'dreizehn': 13, 'vierzehn': 14,
    'fünfzehn': 15, 'sechzehn': 16, 'siebzehn': 17, 'achtzehn': 18, 'neunzehn': 19, 'zwanzig': 20,
    'dreißig': 30, 'vierzig': 40, 'fünfzig': 50, 'sechzig': 60, 'siebzig': 70, 'achtzig': 80,
    'neunzig': 90}.entries) _fold(e.key): e.value};

int? _below100(String word) {
  final t = _tens[word] ?? _units[word];
  if (t != null) return t;
  // "einundzwanzig": unit + "und" + ten
  final i = word.indexOf('und');
  if (i > 0) {
    final u = _units[word.substring(0, i)];
    final r = _tens[word.substring(i + 3)];
    if (u != null && r != null && r >= 20) return u + r;
  }
  return null;
}

/// A number word up to 199, also joined ("hundertzwanzig"), or null.
int? _wordNumber(String word) {
  for (final prefix in const ['einhundert', 'hundert']) {
    if (word.startsWith(prefix)) {
      final rest = word.substring(prefix.length);
      if (rest.isEmpty) return 100;
      final r = _below100(rest);
      return r == null ? null : 100 + r;
    }
  }
  return _below100(word);
}

/// The number at the start of [words] and how many words it used, or null.
({int value, int used})? _number(List<String> words) {
  if (words.isEmpty) return null;
  final digits = int.tryParse(words.first);
  if (digits != null) return (value: digits, used: 1);
  if ((words.first == 'hundert' || words.first == 'einhundert') && words.length > 1) {
    final tail = _below100(words[1]);
    if (tail != null) return (value: 100 + tail, used: 2);
  }
  final v = _wordNumber(words.first);
  return v == null ? null : (value: v, used: 1);
}

const _limitWords = {'tempolimit', 'tempo', 'limit'};
const _worksWords = {'baustelle', 'baustellen'};
const _closureWords = {'sperre', 'sperrung', 'strasensperre'};
const _undoWords = {'zuruck', 'ruckgangig', 'abbrechen', 'loschen'};
const _filler = {'ist', 'sind'};
const _unitWords = {'kilometer', 'kilometern', 'km', 'h', 'stundenkilometer', 'pro', 'stunde'};
const _endLimit = {'ende', 'aufgehoben', 'aufhebung', 'vorbei', 'zu ende', 'beendet', 'kein limit', 'frei'};
const _endWorks = {'ende', 'aufgehoben', 'vorbei', 'zu ende', 'beendet', 'fertig'};

/// Turns what the speech recognition heard into a command. Only a phrase
/// that begins with a keyword counts, anything else gives null. Digits and
/// number words work, so do the usual misheard forms ("Tempo Limit").
/// Talk before "Tempolimit …" or "Baustelle …" is skipped: the recogniser
/// often hears the car or the radio first. The value must still end the phrase.
VoiceCommand? parseVoiceCommand(String heard) {
  var text = heard.toLowerCase().replaceAll('km/h', ' km h ').replaceAll('tempo limit', 'tempolimit');
  text = text.replaceAll(RegExp(r'[.,!?;:\-]'), ' ');
  final words = [for (final w in text.split(RegExp(r'\s+'))) if (w.isNotEmpty) _fold(w)];
  for (var i = words.length - 1; i > 0; i--) {
    if (!_limitWords.contains(words[i]) && !_worksWords.contains(words[i])) continue;
    final c = _phrase(words.sublist(i));
    if (c != null) return c;
  }
  return _phrase(words);
}

VoiceCommand? _phrase(List<String> words) {
  if (words.isEmpty) return null;
  final head = words.first;
  final rest = words.sublist(1);
  if (_limitWords.contains(head)) return _limit(rest);
  if (_worksWords.contains(head)) return _works(rest);
  if (rest.isNotEmpty) return null; // the single words must stand alone
  if (_closureWords.contains(head)) return const ReportClosure();
  if (head == 'stau') return const ReportJam();
  if (_undoWords.contains(head)) return const UndoLast();
  return null;
}

bool _isEnd(List<String> rest, Set<String> ends) =>
    rest.isNotEmpty && ends.contains([for (final w in rest) if (!_filler.contains(w)) w].join(' '));

/// The sign after the keyword: valid, rejected, or null if there is no number.
VoiceCommand? _value(List<String> rest, VoiceCommand Function(int) make) {
  final n = _number(rest);
  if (n == null) return null;
  if (rest.skip(n.used).any((w) => !_unitWords.contains(w))) return null;
  final v = n.value;
  if (v < 10 || v > 130 || v % 10 != 0) return const RejectedLimit();
  return make(v);
}

VoiceCommand? _limit(List<String> rest) {
  if (_isEnd(rest, _endLimit)) return const LiftLimit();
  return _value(rest, SetLimit.new);
}

VoiceCommand? _works(List<String> rest) {
  if (rest.isEmpty) return const StartRoadworks();
  if (_isEnd(rest, _endWorks)) return const EndRoadworks();
  return _value(rest, StartRoadworks.new);
}
