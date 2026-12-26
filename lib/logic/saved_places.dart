import '../models.dart';

/// Searches the saved places (last destinations, home, work) without network.
/// Tolerant: "Str." and "Straße" are the same, case, umlauts and "ß" do not
/// matter. Every word typed has to be found in the place.
class SavedPlaces {
  static String normalize(String s) {
    var t = s.toLowerCase();
    // Accents go; "ä" and "ae" end up the same ("Müller" = "Mueller").
    const from = 'äöüàáâãåèéêëìíîïòóôõùúûñç';
    const to = 'aouaaaaaeeeeiiiiooooouuunc';
    for (var i = 0; i < from.length; i++) {
      t = t.replaceAll(from[i], to[i]);
    }
    t = t.replaceAll('ß', 'ss').replaceAll('ae', 'a').replaceAll('oe', 'o').replaceAll('ue', 'u');
    // "Lindenhofstr." / "Lindenhof str" / "Lindenhofstraße" -> "...strasse"
    t = t.replaceAllMapped(RegExp(r'str\b\.?'), (_) => 'strasse');
    t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static List<Place> search(String query, {Place? home, Place? work, List<Place> recent = const []}) {
    final words = normalize(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final seen = <String>{};
    final out = <Place>[];
    void add(Place? p, PlaceSign sign, [String extra = '']) {
      if (p == null) return;
      final hay = normalize('${p.name} ${p.subtitle} $extra');
      if (words.every(hay.contains) && seen.add('${p.name}|${p.subtitle}')) {
        out.add(Place(name: p.name, subtitle: p.subtitle, location: p.location, sign: sign));
      }
    }

    add(home, PlaceSign.home, 'zuhause daheim home');
    add(work, PlaceSign.work, 'arbeit work');
    for (final p in recent) {
      add(p, PlaceSign.saved);
    }
    return out;
  }
}
