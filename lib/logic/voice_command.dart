import 'game/sign_kind.dart';
import 'time_window.dart';

part 'voice_command_game.dart';
part 'voice_command_time.dart';
part 'voice_command_ahead.dart';
part 'voice_command_advance.dart';
part 'voice_command_exit.dart';
part 'voice_command_hearing.dart';
part 'voice_command_length.dart';
part 'voice_command_remove.dart';
part 'voice_command_several.dart';

/// What the driver can say while the microphone mode is on.
sealed class VoiceCommand {
  const VoiceCommand();
}

/// "Tempolimit 50": own speed limit; with [window] ("Tempo 80, Uhrzeit 6 bis
/// 22") it holds only in those hours.
class SetLimit extends VoiceCommand {
  final int kmh;
  final TimeWindow? window;
  const SetLimit(this.kmh, [this.window]);
  @override
  bool operator ==(Object other) => other is SetLimit && other.kmh == kmh && other.window == window;
  @override
  int get hashCode => Object.hash('limit', kmh, window);
  @override
  String toString() => window == null ? 'SetLimit($kmh)' : 'SetLimit($kmh, $window)';
}

/// "Uhrzeit 6 bis 22" alone: the hours for the limit just said.
class AddHours extends VoiceCommand {
  final TimeWindow window;
  const AddHours(this.window);
  @override
  bool operator ==(Object other) => other is AddHours && other.window == window;
  @override
  int get hashCode => Object.hash('hours', window);
  @override
  String toString() => 'AddHours($window)';
}

/// "Tempo 80, Uhrzeit ..." with hours that could not be read: nothing is
/// saved, the driver is told.
class TimeNotHeard extends VoiceCommand {
  const TimeNotHeard();
  @override
  String toString() => 'TimeNotHeard';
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

/// "Testansage": Navi answers that it hears and speaks. [clear] false: only
/// heard unclearly ("Ansage", "Test an"), then the answer is negative.
class TestCall extends VoiceCommand {
  final bool clear;
  const TestCall([this.clear = true]);
  @override
  bool operator ==(Object other) => other is TestCall && other.clear == clear;
  @override
  int get hashCode => Object.hash('test', clear);
  @override
  String toString() => 'TestCall($clear)';
}

/// "Ortschaft": the town limit of 50 applies from here on.
class StartTown extends VoiceCommand {
  const StartTown();
  @override
  String toString() => 'StartTown';
}

/// "Ortschaft Ende": the town limit no longer applies.
class EndTown extends VoiceCommand {
  const EndTown();
  @override
  String toString() => 'EndTown';
}

/// "Tempo 80 minus 20 Meter": [sign] counts [meters] before the car; without
/// a sign ("minus 20 Meter") the one just set moves back.
class SetBack extends VoiceCommand {
  final VoiceCommand? sign;
  final int meters;
  const SetBack(this.sign, this.meters);
  @override
  bool operator ==(Object other) => other is SetBack && other.meters == meters && '${other.sign}' == '$sign';
  @override
  int get hashCode => Object.hash('back', '$sign', meters);
  @override
  String toString() => 'SetBack($sign, $meters)';
}

/// Folds umlauts and "ss" so "fünf", "fuenf" and "funf" are one word.
String _fold(String w) => w
    .replaceAll('ä', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ß', 's')
    .replaceAll('ae', 'a')
    .replaceAll('oe', 'o')
    .replaceAll('ue', 'u')
    .replaceAll('ss', 's');

final _units = {
  for (final e in const {
    'ein': 1,
    'eins': 1,
    'zwei': 2,
    'drei': 3,
    'vier': 4,
    'fünf': 5,
    'sechs': 6,
    'sieben': 7,
    'acht': 8,
    'neun': 9,
  }.entries)
    _fold(e.key): e.value,
};
final _tens = {
  for (final e in const {
    'zehn': 10,
    'elf': 11,
    'zwölf': 12,
    'dreizehn': 13,
    'vierzehn': 14,
    'fünfzehn': 15,
    'sechzehn': 16,
    'siebzehn': 17,
    'achtzehn': 18,
    'neunzehn': 19,
    'zwanzig': 20,
    'dreißig': 30,
    'vierzig': 40,
    'fünfzig': 50,
    'sechzig': 60,
    'siebzig': 70,
    'achtzig': 80,
    'neunzig': 90,
  }.entries)
    _fold(e.key): e.value,
};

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

/// A number word up to 999, also joined ("hundertzwanzig", "zweihundert"), or null.
int? _wordNumber(String word) {
  final cut = word.indexOf('hundert');
  final hundreds = cut > 0 ? _units[word.substring(0, cut)] : null;
  if (hundreds != null && hundreds > 1) {
    final rest = word.substring(cut + 7);
    final tail = rest.isEmpty ? 0 : _below100(rest);
    return tail == null ? null : hundreds * 100 + tail;
  }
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

const _limitWords = {'tempolimit', 'tempolimits', 'tempo', 'limit', 'limits', 'geschwindigkeit'};
const _worksWords = {'baustelle', 'baustellen'};
const _testWords = {
  'testansage', 'testansagen', 'testdurchsage', 'testdurchsagen', 'testfrage', 'testfragen', 'mikrofontest', 'test', //
};
const _townStart = {'ortschaft', 'ort', 'ortseingang', 'ortsanfang'};
const _townEnd = {'ortsende', 'ortsausgang', 'ortschaftende', 'ortschaftsende'};
const _closureWords = {'sperre', 'sperrung', 'strasensperre'};
const _undoWords = {'zuruck', 'ruckgangig', 'abbrechen', 'loschen'};

/// Little words around the value that change nothing: "Tempolimit auf 50 bitte".
const _filler = {'ist', 'sind', 'auf', 'in', 'bitte', 'jetzt', 'hier', 'nun', 'mal', 'geandert', 'fur'};
const _unitWords = {'kilometer', 'kilometern', 'km', 'h', 'stundenkilometer', 'pro', 'stunde'};
const _endLimit = {'ende', 'aufgehoben', 'aufhebung', 'vorbei', 'zu ende', 'beendet', 'kein limit', 'frei'};
const _endWorks = {'ende', 'aufgehoben', 'vorbei', 'zu ende', 'beendet', 'fertig'};

/// Turns what the speech recognition heard into a command. Only a phrase
/// that begins with a keyword counts, anything else gives null. Digits and
/// number words work, so do the usual misheard forms ("Tempo Limit").
/// Talk before "Tempolimit …" or "Baustelle …" is skipped: the recogniser
/// often hears the car or the radio first. The value must still end the phrase.
List<String> _words(String heard) {
  var text = heard
      .toLowerCase()
      .replaceAll('test ansage', 'testansage')
      .replaceAll('test durchsage', 'testdurchsage')
      .replaceAll('test frage', 'testfrage')
      .replaceAll('mikrofon test', 'mikrofontest')
      .replaceAll('km/h', ' km h ');
  text = text.replaceAllMapped(RegExp(r'(\d)[.,](\d)'), (m) => '${m[1]} komma ${m[2]}');
  text = text.replaceAll(RegExp(r'[.,!?;:\-–—]'), ' ').replaceAll('tempo limit', 'tempolimit');
  // "Tempolimit50" and "50er": the digits stand alone.
  text = text.replaceAllMapped(RegExp(r'([a-zäöüß])(\d)'), (m) => '${m[1]} ${m[2]}');
  text = text.replaceAllMapped(RegExp(r'(\d)er\b'), (m) => '${m[1]}');
  // "50m", "2km" as the recogniser writes them.
  text = text.replaceAllMapped(RegExp(r'(\d)(k?m)\b'), (m) => '${m[1]} ${m[2]}');
  text = text.replaceAll(RegExp(r'\bvor ?fahrts? ?stra(ß|ss)e'), 'vorfahrtsstraße');
  return [
    for (final w in text.split(RegExp(r'\s+')))
      if (w.isNotEmpty) _heardAs(_fold(w)),
  ];
}

/// The most metres "minus ..." takes.
const maxBackMeters = 500;
const _meterWords = {'meter', 'metern', 'meters', 'm'};

/// The recogniser also writes "80 - 20 m" for "80 minus 20 m".
String _spellMinus(String heard) =>
    heard.replaceAll(RegExp(r'(^|\s)[-–−]\s*(?=\d)|(?<=\d)\s*[-–−]\s*(?=\d)'), ' minus ');

/// "... minus 20 Meter".
VoiceCommand? _setBack(String heard) {
  final words = _words(_spellMinus(heard));
  final i = words.lastIndexOf('minus');
  if (i < 0) return null;
  final n = _number(words.sublist(i + 1));
  if (n == null || n.value < 1) return null;
  final unit = words.sublist(i + 1 + n.used);
  if (unit.isNotEmpty && !(unit.length == 1 && _meterWords.contains(unit.first))) return null;
  final tooFar = n.value > maxBackMeters;
  if (i == 0) {
    if (unit.isEmpty) return null;
    return tooFar ? const TooFarBack(alone: true) : SetBack(null, n.value);
  }
  final sign = parseVoiceCommand(words.sublist(0, i).join(' '));
  if (tooFar) return sign is ReportSigns ? const TooFarBack() : null;
  return switch (sign) {
    SetLimit() || LiftLimit() || StartTown() || EndTown() || AddHours() || ReportSigns() => SetBack(sign, n.value),
    _ => null,
  };
}

VoiceCommand? parseVoiceCommand(String heard) {
  final lasting = _lasting(heard);
  if (lasting != null) return lasting;
  final ahead = _advance(heard);
  if (ahead != null) return ahead;
  final back = _setBack(heard);
  if (back != null) return back;
  final words = _plainRemoval(_words(heard));
  final exit = _exitLimit(words);
  if (exit != null) return exit;
  final none = _noWorksLeft(words);
  if (none != null) return none;
  final game = _gameCommand(words);
  if (game != null) return game;
  for (var i = words.length - 1; i > 0; i--) {
    if (!_limitWords.contains(words[i]) && !_worksWords.contains(words[i])) continue;
    final c = _phrase(words.sublist(i));
    if (c is SetLimit && i == 1 && words.first == 'ende') return const LiftLimit(); // "Ende Tempo 30"
    if (c != null) return c;
  }
  return _phrase(words);
}

/// True if [heard] has a command word of the speed limit near its end but no
/// number after it: "Tempolimit", "Tempolimit fümpf". Ordinary talk with
/// "Tempo" in it does not count.
bool limitWordWithoutValue(String heard) {
  final words = _words(heard);
  for (var i = words.length - 1; i >= 0; i--) {
    if (!const {'tempolimit', 'tempolimits', 'limit', 'limits'}.contains(words[i])) continue;
    final rest = words.sublist(i + 1);
    return rest.length <= 2 && _number(rest) == null && parseVoiceCommand(heard) == null;
  }
  return false;
}

/// True if [heard] is only a word of the speed limit ("Tempo"): the driver
/// says the number after a pause.
bool isLimitWordAlone(String heard) {
  final words = _words(heard);
  return words.length == 1 && _limitWords.contains(words.first);
}

/// True if [heard] holds any command word: then the other readings of the
/// recogniser are worth a look.
bool hasCommandWord(String heard) =>
    _hasGameWord(_words(heard)) ||
    _words(heard).any(
      (w) =>
          _limitWords.contains(w) ||
          _worksWords.contains(w) ||
          _closureWords.contains(w) ||
          _undoWords.contains(w) ||
          w == 'stau' ||
          _testWords.contains(w) ||
          _townStart.contains(w) ||
          _townEnd.contains(w) ||
          w == 'minus' ||
          w == 'uhrzeit',
    );

VoiceCommand? _phrase(List<String> words) {
  if (words.isEmpty) return null;
  final head = words.first;
  final rest = words.sublist(1);
  if (_limitWords.contains(head)) return _limit(rest);
  if (_worksWords.contains(head)) return _works(rest);
  if (head == 'uhrzeit') return _hoursOnly(rest);
  if (head == 'test' && rest.length == 1 && rest.first == 'an') return const TestCall(false);
  if (words.join(' ') == 'horst du mich') return const TestCall();
  final town = _removeTown(words) ?? _endOfTown(words) ?? _bareTimedLimit(words);
  if (town != null) return town;
  if (_townStart.contains(head)) return _town(rest);
  if (_townEnd.contains(head))
    return [
          for (final w in rest)
            if (!_filler.contains(w)) w,
        ].isEmpty
        ? const EndTown()
        : null;
  if (rest.isNotEmpty) return null;
  if (_testWords.contains(head)) return const TestCall();
  if (head == 'ansage') return const TestCall(false); // the single words must stand alone
  if (_closureWords.contains(head)) return const ReportClosure();
  if (head == 'stau') return const ReportJam();
  if (_undoWords.contains(head)) return const UndoLast();
  return null;
}

bool _isEnd(List<String> rest, Set<String> ends) =>
    rest.isNotEmpty &&
    ends.contains(
      [
        for (final w in rest)
          if (!_filler.contains(w)) w,
      ].join(' '),
    );

/// The sign after the keyword: valid, rejected, or null if there is no number.
VoiceCommand? _value(List<String> all, VoiceCommand Function(int) make) {
  final rest = [
    for (final w in all)
      if (!_filler.contains(w)) w,
  ];
  final n = _number(rest);
  if (n == null) return null;
  if (rest.skip(n.used).any((w) => !_unitWords.contains(w))) return null;
  final v = n.value;
  if (v < 10 || v > 130 || v % 10 != 0) return const RejectedLimit();
  return make(v);
}

VoiceCommand? _limit(List<String> rest) {
  final remove = _removeLimit(rest);
  if (remove != null) return remove;
  if (_isEnd(rest, _endLimit)) return const LiftLimit();
  final n = _number(rest);
  if (n != null && _isEnd(rest.sublist(n.used), _endLimit)) return const LiftLimit(); // "Tempo 30 Ende"
  final timed = _timedLimit(rest);
  if (timed != null) return timed;
  return _value(rest, SetLimit.new);
}

VoiceCommand? _works(List<String> all) {
  final rest = [
    for (final w in all)
      if (!_filler.contains(w)) w,
  ];
  if (rest.isEmpty) return const StartRoadworks();
  if (_isEnd(rest, _endWorks)) return const EndRoadworks();
  return _worksGone(rest) ?? _worksAhead(all) ?? _value(rest, StartRoadworks.new);
}

/// "Ortschaft", "Ortschaft Anfang", "Ortschaft Ende", "Ortschaft zu Ende": only
/// as the whole sentence, like "Stau". "Ort" in a sentence is no command.
VoiceCommand? _town(List<String> all) {
  final rest = [
    for (final w in all)
      if (!_filler.contains(w)) w,
  ];
  if (rest.isEmpty || rest.join(' ') == 'anfang' || rest.join(' ') == 'beginnt') return const StartTown();
  if (_isEnd(rest, _endWorks)) return const EndTown();
  return null;
}
