part of 'voice_command.dart';

/// "Tempo 70 in 300 Meter", "Ampel voraus", "Stoppschild in 200 Metern": the
/// [what] is [meters] ahead of the place where the driver spoke; without a
/// distance [meters] is null and the place is guessed. Roadworks keep their
/// own [RoadworksAhead] when a distance is said.
class Advance extends VoiceCommand {
  final VoiceCommand what;
  final int? meters;
  const Advance(this.what, this.meters);
  bool get tooFar => meters != null && meters! > maxWorksAheadMeters;
  @override
  bool operator ==(Object other) => other is Advance && other.meters == meters && '${other.what}' == '$what';
  @override
  int get hashCode => Object.hash('advance', '$what', meters);
  @override
  String toString() => 'Advance($what, $meters)';
}

const _aheadWords = {'voraus', 'vorne', 'vorn', 'kommt', 'kommen', 'gleich'};
const _aheadFiller = {'kreuzung', 'einmundung', 'kreuzungen'};
const _distStops = <String>{..._distTail, 'kommt', 'kommen', 'gleich'};

/// A distance in [words] with a lead ("in 30 Meter", "minus 1500 Meter" above
/// the most "minus" can mean) or a tail ("200 Meter voraus").
({int from, int to, int meters, bool voraus})? _aheadDistance(List<String> words) {
  for (var i = 0; i < words.length; i++) {
    final size = _size(words.sublist(i));
    if (size == null || i + size.used >= words.length) continue;
    final unit = words[i + size.used];
    final km = _kmUnits.contains(unit);
    if (!km && !_mUnits.contains(unit)) continue;
    final metres = (size.value * (km || size.inKm ? 1000 : 1)).round();
    var to = i + size.used + 1, voraus = false;
    while (to < words.length && _distStops.contains(words[to])) {
      voraus = voraus || _aheadWords.contains(words[to]);
      to++;
    }
    var from = i;
    final lead = i > 0 ? words[i - 1] : '';
    var led = false;
    if (lead == 'in' || (lead == 'minus' && metres > maxBackMeters)) {
      from = i - 1;
      led = true;
    } else {
      while (from > 0 && const {'ca', 'circa', 'etwa', 'ungefahr', 'noch'}.contains(words[from - 1])) {
        from--;
      }
      if (from > 0 && words[from - 1] == 'in') {
        from--;
        led = true;
      }
    }
    if (!led && !voraus) continue;
    if (metres < 10) continue;
    return (from: from, to: to, meters: metres, voraus: voraus);
  }
  return null;
}

/// "Tempo 70 in 30 Meter", "70 in 30 Meter", "Ampel, Kreuzung voraus": null
/// if the sentence says nothing ahead.
VoiceCommand? _advance(String heard) {
  final words = _words(heard);
  if (words.isEmpty || words.length > 14) return null;
  final far = _aheadDistance(words);
  // Navi's own lines read "Baustelle voraus in 300 Metern": never a command.
  if (far != null && words.take(far.from).any(_aheadWords.contains)) return null;
  var rest = far == null
      ? [for (final w in words) w]
      : [...words.sublist(0, far.from), ...words.sublist(far.to)];
  var voraus = far?.voraus ?? false;
  if (far == null) {
    if (!words.any(_aheadWords.contains)) return null;
    voraus = true;
  }
  rest = [for (final w in rest) if (!_aheadWords.contains(w) && !_aheadFiller.contains(w)) w];
  if (rest.isEmpty || !(far != null || voraus)) return null;
  var what = parseVoiceCommand(rest.join(' '));
  if (what == null) {
    // "70 in 30 Meter": the limit word is left out.
    final n = rest.length == 1 ? _number(rest) : null;
    if (far != null && n != null && n.value >= 10 && n.value <= 130 && n.value % 10 == 0) what = SetLimit(n.value);
  }
  final meters = far?.meters;
  return switch (what) {
    StartRoadworks(:final kmh) when kmh == null => meters == null
        ? const Advance(StartRoadworks(), null)
        : meters < minWorksAheadMeters ? null : RoadworksAhead(meters),
    SetLimit() || LiftLimit() || StartTown() || EndTown() || ReportSigns() => Advance(what!, meters),
    _ => null,
  };
}

