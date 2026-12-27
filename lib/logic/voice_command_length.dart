part of 'voice_command.dart';

/// The lengths a sign or a limit can have, in metres.
const minLengthMeters = 50;
const maxLengthMeters = 20000;

/// "Tempo 80 für 2 Kilometer", "Schild Wild 1,2 km": [sign] holds only
/// [meters] far. Without a sign ("800 Meter") the one just said gets it.
class Lasting extends VoiceCommand {
  final VoiceCommand? sign;
  final int meters;
  const Lasting(this.sign, this.meters);
  bool get fits => meters >= minLengthMeters && meters <= maxLengthMeters;
  @override
  bool operator ==(Object other) => other is Lasting && other.meters == meters && '${other.sign}' == '$sign';
  @override
  int get hashCode => Object.hash('lasting', '$sign', meters);
  @override
  String toString() => 'Lasting($sign, $meters)';
}

const _lengthLead = {
  'fur',
  'auf',
  'ca',
  'circa',
  'etwa',
  'ungefahr',
  'noch',
  'uber',
  'den',
  'die',
  'nachste',
  'nachsten',
};
const _lengthTail = {'lang', 'lange'};
const _speedTail = {'h', 'pro', 'stunde'};

/// The length in [words] and the other words; null if there is none. A
/// distance ("in 2 Kilometern", "... voraus") and "minus 20 Meter" are none.
({int meters, List<String> rest, bool stretch})? _takeLength(List<String> words) {
  for (var i = 0; i < words.length; i++) {
    final one =
        const {'ein', 'einen', 'einem'}.contains(words[i]) && i + 1 < words.length && _kmUnits.contains(words[i + 1]);
    final size = one ? (value: 1.0, used: 1, inKm: false) : _size(words.sublist(i));
    if (size == null) continue;
    final at = i + size.used;
    if (at >= words.length) continue;
    final km = _kmUnits.contains(words[at]);
    if (!km && !_mUnits.contains(words[at])) continue;
    var after = words.sublist(at + 1);
    final long = after.isNotEmpty && _lengthTail.contains(after.first);
    if (long) after = after.sublist(1);
    if (after.isNotEmpty && (_speedTail.contains(after.first) || _distTail.contains(after.first))) return null;
    var from = i;
    while (from > 0 && _lengthLead.contains(words[from - 1])) {
      from--;
    }
    if (from > 0 && (words[from - 1] == 'minus' || words[from - 1] == 'in')) continue;
    final meters = (size.value * (km || size.inKm ? 1000 : 1)).round();
    final stretch = long || words.sublist(from, i).any(const {'fur', 'auf', 'uber'}.contains);
    return (meters: meters, rest: [...words.sublist(0, from), ...after], stretch: stretch);
  }
  return null;
}

/// A written dash is "minus" only before a small number of metres:
/// "Wild – 800 Meter" or "Wild – 1,2 km" is a length.
String _dashes(String heard) => _spellMinus(
  heard.replaceAll(
    RegExp(
      r'[-–−]\s*(?=(?:\d+[.,]\d|\d+\s*(?:km|kilometer)|(?:50[1-9]|5[1-9]\d|[6-9]\d\d|\d{4,})(?!\d)))',
      caseSensitive: false,
    ),
    ' ',
  ),
);

/// A sentence with a length: for a limit or for signs, alone or with "minus".
VoiceCommand? _lasting(String heard) {
  final taken = _takeLength(_words(_dashes(heard)));
  if (taken == null) return null;
  if (taken.rest.every(_filler.contains)) return Lasting(null, taken.meters);
  final command = parseVoiceCommand(taken.rest.join(' '));
  // "Stopp 100 Meter": the plate says how far ahead it is.
  if (!taken.stretch && command is ReportSigns && command.kinds.every((k) => k.atOnePlace)) {
    return Advance(command, taken.meters);
  }
  Lasting? wrap(VoiceCommand? c) => c is SetLimit || c is ReportSigns ? Lasting(c, taken.meters) : null;
  if (command is SetBack) {
    final sign = wrap(command.sign);
    return sign == null ? null : SetBack(sign, command.meters);
  }
  return wrap(command);
}
