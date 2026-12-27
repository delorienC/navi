import 'route_wish.dart';

/// Texts for choosing a route.
class RouteChoiceTexts {
  static const names = {
    RouteWish.fastest: 'Schnellste',
    RouteWish.shortest: 'Kürzeste',
    RouteWish.easy: 'Bequemste',
    RouteWish.economical: 'Sparsamste',
    RouteWish.scenic: 'Schönste',
    RouteWish.outing: 'Ausflug',
  };
  static const all = 'Alle vier';
  static const other = 'Weitere';
  static const pending = 'Weitere Routen folgen …';
  static const legend =
      'Bequemste Route: wenig Ampeln, wenig Lenken. Die sparsamste ist geschätzt, '
      'ohne Steigungen; deine Wahl gilt auch, wenn Navi neu rechnet.';

  static String name(Set<RouteWish> wishes) => wishes.isEmpty
      ? other
      : wishes.containsAll(RouteWish.plain)
      ? all
      : [
          for (final w in RouteWish.values)
            if (wishes.contains(w)) names[w],
        ].join(' · ');

  static String lights(int n) => switch (n) {
    0 => 'ohne Ampeln',
    1 => '1 Ampel',
    _ => '$n Ampeln',
  };

  static String _spokenName(Set<RouteWish> wishes) {
    final all = [
      for (final w in RouteWish.values)
        if (wishes.contains(w)) names[w]!,
    ];
    if (all.isEmpty) return other;
    final words = [all.first, for (final n in all.skip(1)) n.toLowerCase()];
    if (words.length == 1) return words.single;
    return '${words.take(words.length - 1).join(', ')} und ${words.last}';
  }

  static String _count(int n, String one, String more) => n == 1 ? '1 $one' : '$n $more';

  static String semantics(
    Set<RouteWish> wishes, {
    required double seconds,
    required double metres,
    int? lights,
    required bool chosen,
  }) {
    final spoken = spokenLengths(seconds: seconds, metres: metres);
    return [
          '${_spokenName(wishes)} Route',
          spoken.time,
          spoken.way,
          if (lights != null) RouteChoiceTexts.lights(lights),
        ].join(', ') +
        (chosen ? '. Ausgewählt.' : '. Tippen zum Auswählen.');
  }

  /// "1 Stunde 5 Minuten" and "18 Kilometer".
  static ({String time, String way}) spokenLengths({required double seconds, required double metres}) {
    final minutes = (seconds / 60).round();
    final h = minutes ~/ 60, m = minutes % 60;
    final time = [
      if (h > 0) _count(h, 'Stunde', 'Stunden'),
      if (m > 0 || h == 0) _count(m, 'Minute', 'Minuten'),
    ].join(' ');
    final km = metres < 10000
        ? '${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} Kilometer'
        : '${(metres / 1000).round()} Kilometer';
    return (time: time, way: km);
  }
}
