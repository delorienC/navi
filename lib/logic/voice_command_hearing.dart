part of 'voice_command.dart';

/// What the recogniser often writes for a word of ours (folded). Numbers are
/// only mapped where the sound is one limit and no other.
const _heardForms = {
  'baustelle': {'baustele', 'bausteller', 'baustellen', 'bau stelle', 'baustelle.', 'baustehle', 'bauchstelle'},
  'tempolimit': {'tempolimmit', 'tempolimitt', 'tempolimet'},
  'ortschaft': {'ortschafft', 'ortschaften', 'ortschaf'},
  'rollsplitt': {'rollsplit', 'goldsplitt', 'goldsplit'},
  'navi': {'navy', 'navie', 'nawi'},
  'voraus': {'vorraus', 'voraus.', 'vorauss', 'vor aus'},
  'meter': {'metter', 'metar', 'meta'},
  'metern': {'mettern', 'metarn'},
  'kilometer': {'kilometa', 'kilomata'},
  'funfzig': {'fumfzig', 'funfzich', 'fufzig', 'funfzick'},
  'sechzig': {'sechzich', 'sechzick'},
  'siebzig': {'siebzich', 'siebzick', 'sibzig'},
  'achtzig': {'achzig', 'achtzich', 'achtzick'},
  'neunzig': {'neunzich', 'neunzick'},
  'vierzig': {'vierzich', 'vierzick'},
  'dreisig': {'dreisich', 'dreisick', 'dreisig'},
  'zwanzig': {'zwanzich', 'zwanzick'},
  'hundert': {'hunnert', 'hundat'},
  'tausend': {'tausent', 'tausen'},
};

final _heardMap = {
  for (final e in _heardForms.entries)
    for (final w in e.value) foldSpelling(w): foldSpelling(e.key),
};

/// The word we meant when the recogniser wrote [w] in a known wrong way, else
/// [w]. Never a guess between two numbers: only forms that sound like one.
String _heardAs(String w) {
  final known = _heardMap[w];
  if (known != null) return known;
  if (w.length < 8) return w;
  for (final target in const ['baustelle', 'tempolimit', 'ortschaft']) {
    if (w != target && _oneEdit(w, target)) return target;
  }
  return w;
}

/// True if [a] and [b] differ by one letter added, left out or changed.
bool _oneEdit(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  if (a.length == b.length) return a.substring(i + 1) == b.substring(i + 1);
  final long = a.length > b.length ? a : b, short = a.length > b.length ? b : a;
  return long.substring(i + 1) == short.substring(i);
}
