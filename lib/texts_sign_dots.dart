/// The dots that show on the map where signs stand.
class SignDotTexts {
  static const switchTitle = 'Schilder auf der Karte';
  static const switchNote = 'Blaue Punkte. Die Bilder zeigt die Liste.';

  static const legend =
      'Blauer Punkt: Hier steht ein Schild, von dir oder aus OpenStreetMap, ohne Gewähr. Deine Ansage ersetzt '
      'OpenStreetMap, und das Schild an der Straße geht immer vor.';

  /// Each of the [labels] ends with one full stop.
  static String semantics(List<String> labels) {
    final names = [for (final l in labels) l.endsWith('.') ? l : '$l.'].join(' ');
    return labels.length == 1 ? 'Schild: $names' : '${labels.length} Schilder: $names';
  }
}
