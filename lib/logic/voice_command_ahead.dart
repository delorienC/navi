part of 'voice_command.dart';

/// The farthest "Baustelle ... voraus" reaches, in metres.
const maxWorksAheadMeters = 10000;

/// The nearest it reaches: nearer than this is no "ahead".
const minWorksAheadMeters = 50;

/// "Baustelle 2 Kilometer voraus", "Baustelle in 800 Metern": roadworks
/// [meters] ahead of the place where the driver spoke. A distance is never a
/// limit.
class RoadworksAhead extends VoiceCommand {
  final int meters;

  /// "Baustelle 80 in 1000 Meter": the limit that holds from there on.
  final int? kmh;
  const RoadworksAhead(this.meters, [this.kmh]);
  bool get tooFar => meters > maxWorksAheadMeters;
  @override
  bool operator ==(Object other) => other is RoadworksAhead && other.meters == meters && other.kmh == kmh;
  @override
  int get hashCode => Object.hash('ahead', meters, kmh);
  @override
  String toString() => kmh == null ? 'RoadworksAhead($meters)' : 'RoadworksAhead($meters, $kmh)';
}

/// "Baustelle löschen", "Baustelle weg", "Baustelle ist nicht mehr da", "keine Baustelle mehr".
class RoadworksGone extends VoiceCommand {
  const RoadworksGone();
  @override
  String toString() => 'RoadworksGone';
}

const _distLead = {'in', 'ca', 'circa', 'etwa', 'ungefahr', 'noch'};
const _distTail = {'voraus', 'vorne', 'vorn', 'entfernt', 'weiter', 'da', 'dort'};
const _kmUnits = {'kilometer', 'kilometern', 'km'};
const _mUnits = {'meter', 'metern', 'm'};
const _halves = {'anderthalb': 1.5, 'eineinhalb': 1.5, 'zweieinhalb': 2.5, 'dreieinhalb': 3.5, 'viereinhalb': 4.5};
final _bigNumbers = {
  'tausend': 1000,
  'eintausend': 1000,
  for (var h = 2; h <= 9; h++) '${unitWordValues.entries.firstWhere((e) => e.value == h).key}hundert': h * 100,
};

/// The size at the start of [words]: a number (also "zwei komma fünf", "800",
/// "anderthalb", "einen halben") and how many words it took. A unit may
/// follow; [inKm] is true if the size is a half-form (always kilometres).
({double value, int used, bool inKm})? _size(List<String> words) {
  if (words.isEmpty) return null;
  final half = _halves[words.first];
  if (half != null) return (value: half, used: 1, inKm: true);
  if (words.first == 'halben' || words.first == 'halbe') return (value: 0.5, used: 1, inKm: true);
  if (words.length > 1 && (words.first == 'einen' || words.first == 'ein') && words[1] == 'halben') {
    return (value: 0.5, used: 2, inKm: true);
  }
  final big = _bigNumbers[words.first];
  if (big != null) return (value: big.toDouble(), used: 1, inKm: false);
  final n = numberAt(words);
  if (n == null) return null;
  var value = n.value.toDouble(), used = n.used;
  if (words.length > used + 1 && words[used] == 'komma') {
    final d = numberAt(words.sublist(used + 1));
    if (d != null && d.value < 10) {
      value += d.value / 10;
      used += 1 + d.used;
    }
  }
  return (value: value, used: used, inKm: false);
}

/// "Baustelle 2 Kilometer voraus": the words after "Baustelle" as a distance,
/// or null. In kilometres a number from 10 up (a limit, "50 km/h") needs "in"
/// before it or "voraus" after it; metres and numbers below 10 are clear.
VoiceCommand? _worksAhead(List<String> all) {
  var words = [
    for (final w in all)
      if (w != 'ist' && w != 'bitte' && w != 'jetzt') w,
  ];
  var lead = false;
  while (words.isNotEmpty && _distLead.contains(words.first)) {
    lead = lead || words.first == 'in';
    words = words.sublist(1);
  }
  final size = _size(words);
  if (size == null || words.length <= size.used) return null;
  final unit = words[size.used];
  final km = _kmUnits.contains(unit);
  if (!km && !_mUnits.contains(unit)) return null;
  final tail = words.sublist(size.used + 1);
  if (tail.any((w) => !_distTail.contains(w))) return null;
  final metres = size.value * (km || size.inKm ? 1000 : 1);
  if (km && !size.inKm && size.value >= 10 && !lead && tail.isEmpty) return null; // a limit
  if (metres < minWorksAheadMeters) return null;
  return RoadworksAhead(metres.round());
}

const _goneRests = {
  'weg',
  'loschen',
  'entfernen',
  'entfernt',
  'nicht mehr da',
  'nicht mehr',
  'gibt es nicht mehr',
  'nicht mehr vorhanden',
};

/// "Baustelle weg" and its forms, after the keyword.
VoiceCommand? _worksGone(List<String> rest) => _goneRests.contains(rest.join(' ')) ? const RoadworksGone() : null;

/// "keine Baustelle mehr": the "keine" stands before the keyword.
VoiceCommand? _noWorksLeft(List<String> words) {
  for (var i = 1; i < words.length; i++) {
    if (!_worksWords.contains(words[i]) || words[i - 1] != 'keine') continue;
    final rest = words.sublist(i + 1);
    if (rest.join(' ') == 'mehr' || rest.join(' ') == 'mehr da') return const RoadworksGone();
  }
  return null;
}
