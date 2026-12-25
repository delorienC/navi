import 'route_scenes.dart';
import 'services/format.dart';

/// Texts for the scenic route (Diana).
class ScenicTexts {
  static const pending = 'Suche eine schöne Strecke …';
  static const none = 'Keine schönere Strecke gefunden';
  static const noneSemantics = 'Schönste Route: Diesmal keine schönere Strecke gefunden.';
  static const noneDark = 'Im Dunkeln keine schönere Strecke';
  static const noneDarkSemantics =
      'Schönste Route: Im Dunkeln zählt die Aussicht nicht. Keine schönere Strecke gefunden.';
  static const note = 'Aus Kartendaten geschätzt. Ob Bäume oder Wolken die Sicht verdecken, weiß Navi nicht.';
  static const legend = 'Schönste Route: dauert höchstens doppelt so lange wie die schnellste. $note';

  static const _longestName = 25;
  static const _moon = 'Bei Mondlicht: ';

  static String _count(int n, String one, String more) => n == 1 ? '1 $one' : '$n $more';

  /// The second line of the card: what comes on the way.
  static String line(RouteScenes s) {
    bool fits(String name) => name.isNotEmpty && name.length <= _longestName;
    final sun = s.sun;
    if (sun != null) {
      final what = sun.rise ? 'Sonnenaufgang' : 'Sonnenuntergang';
      final time = formatClock(sun.at.toLocal()), name = sun.view.name;
      return fits(name) ? '$what · $name, gegen $time' : '$what am Aussichtspunkt, gegen $time';
    }
    // By moonlight with nothing but towns it is the same as in the dark.
    final onlyTowns = s.lands.isEmpty && s.sights.every((t) => t.kind == SightKind.town);
    if (s.night || (s.moonlit && onlyTowns)) {
      final towns = [for (final t in s.sights) if (t.kind == SightKind.town) t.name];
      if (towns.isNotEmpty) return 'Bei Nacht durch ${towns.take(2).join(' und ')}';
    }
    if (s.sights.length == 1 && s.lands.isEmpty && fits(s.sights.single.name)) {
      return '${s.moonlit ? _moon : 'Unterwegs: '}${s.sights.single.name}';
    }
    final views = s.count(SightKind.view), castles = s.count(SightKind.castle);
    final monuments = s.count(SightKind.monument), towns = s.count(SightKind.town);
    return (s.moonlit ? _moon : '') + [
      if (views > 0) _count(views, 'Aussichtspunkt', 'Aussichtspunkte'),
      if (castles > 0) _count(castles, 'Burg', 'Burgen'),
      if (monuments > 0) _count(monuments, 'Denkmal', 'Denkmäler'),
      if (towns > 0) _count(towns, 'Altstadt', 'Altstädte'),
      if (s.lands.contains(NiceLand.forest)) 'Wald',
      if (s.lands.contains(NiceLand.vineyards)) 'Weinberge',
      if (s.lands.contains(NiceLand.water)) 'am Wasser',
    ].join(' · ');
  }

  /// [time] and [way] as they are read aloud.
  static String semantics(RouteScenes s, {required String time, required String way, required bool chosen}) =>
      'Schönste Route, $time, $way, ${line(s).replaceAll(' ·', ',')}. Geschätzt. '
      '${chosen ? 'Ausgewählt.' : 'Tippen zum Auswählen.'}';
}
