// Numbers as the speech recognition writes them: digits and German number words.

/// Folds umlauts and "ss" so "fünf", "fuenf" and "funf" are one word.
String foldSpelling(String w) => w
    .replaceAll('ä', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ß', 's')
    .replaceAll('ae', 'a')
    .replaceAll('oe', 'o')
    .replaceAll('ue', 'u')
    .replaceAll('ss', 's');

final unitWordValues = {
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
    foldSpelling(e.key): e.value,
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
    foldSpelling(e.key): e.value,
};

int? _below100(String word) {
  final t = _tens[word] ?? unitWordValues[word];
  if (t != null) return t;
  // "einundzwanzig": unit + "und" + ten
  final i = word.indexOf('und');
  if (i > 0) {
    final u = unitWordValues[word.substring(0, i)];
    final r = _tens[word.substring(i + 3)];
    if (u != null && r != null && r >= 20) return u + r;
  }
  return null;
}

/// A number word up to 999, also joined ("hundertzwanzig", "zweihundert"), or null.
int? _wordNumber(String word) {
  final cut = word.indexOf('hundert');
  final hundreds = cut > 0 ? unitWordValues[word.substring(0, cut)] : null;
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
({int value, int used})? numberAt(List<String> words) {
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
