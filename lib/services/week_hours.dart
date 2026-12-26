/// Hours of the week as a sign names them: (days as bits from Monday, from, to)
/// in quarters of an hour. Without any part they are not known.
class WeekHours {
  final List<(int, int, int)> parts;
  const WeekHours(this.parts);
  static const unknown = WeekHours([]);

  bool get known => parts.isNotEmpty;
  bool get always => parts.length == 1 && parts.single == (127, 0, 96);

  bool contains(DateTime t) {
    final day = 1 << (t.weekday - 1), quarter = t.hour * 4 + t.minute ~/ 15;
    return parts.any((p) => p.$1 & day != 0 && quarter >= p.$2 && quarter < p.$3);
  }
}

/// One may not always park there: never or at [hours] without a [permit] of
/// [zone]; if not [permit], nobody at [hours].
class ParkingRule {
  final bool permit;
  final String zone;
  final WeekHours hours;
  const ParkingRule({this.permit = true, this.zone = '', this.hours = const WeekHours([(127, 0, 96)])});
}
