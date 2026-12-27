part of 'voice_command.dart';

/// Words that may open the hours: "Tempo 80 Uhrzeit 6 bis 22", "... von 6 bis 22 Uhr".
const _timeIntro = {'uhrzeit', 'von', 'zwischen', 'ab'};

/// The time of day at the start of [t] as minutes, or null: "6", "6 Uhr",
/// "6 Uhr 30", "6 30" (from "6:30"), "22 Uhr". 24 is midnight.
int? _clock(List<String> t) {
  final w = [...t];
  while (w.isNotEmpty && w.last == 'uhr') {
    w.removeLast();
  }
  if (w.isEmpty) return null;
  final h = w.first == 'null' ? (value: 0, used: 1) : numberAt(w);
  if (h == null) return null;
  var rest = w.sublist(h.used);
  if (rest.isNotEmpty && rest.first == 'uhr') rest = rest.sublist(1);
  var m = 0;
  if (rest.isNotEmpty) {
    final n = numberAt(rest);
    if (n == null || n.used != rest.length || n.value > 59) return null;
    m = n.value;
  }
  if (h.value > 24 || (h.value == 24 && m > 0)) return null;
  return (h.value % 24) * 60 + m;
}

/// "6 bis 22 Uhr", "6 Uhr 30 bis 22 Uhr", or "6 22 Uhr" (the recogniser
/// drops the dash of "6-22 Uhr"). Null if it is no pair of different times.
TimeWindow? _window(List<String> spec) {
  int? from, to;
  final bis = spec.indexOf('bis');
  if (bis >= 0) {
    from = _clock(spec.sublist(0, bis));
    to = _clock(spec.sublist(bis + 1));
  } else if (spec.isNotEmpty && spec.last == 'uhr') {
    final w = spec.sublist(0, spec.length - 1);
    final a = numberAt(w);
    final b = a == null ? null : numberAt(w.sublist(a.used));
    if (a != null && b != null && a.used + b.used == w.length) {
      from = _clock([w.first]);
      to = _clock(w.sublist(a.used));
    }
  }
  if (from == null || to == null || !TimeWindow.valid(from, to)) return null;
  return TimeWindow(from, to);
}

/// "Tempo 80 Uhrzeit 6 bis 22": a limit with hours. Null if the words after
/// the number are no hours (the plain limit rules go on) or the sentence is
/// not finished ("... Uhrzeit 6 bis"). Hours only count after "Tempo" and a
/// valid number: the time numbers never make a limit.
VoiceCommand? _timedLimit(List<String> all) {
  final rest = [
    for (final w in all)
      if (!_filler.contains(w)) w,
  ];
  final n = numberAt(rest);
  if (n == null) return null;
  final tail = [for (final w in rest.skip(n.used)) w == 'minus' ? 'bis' : w];
  while (tail.isNotEmpty && _unitWords.contains(tail.first)) {
    tail.removeAt(0);
  }
  if (tail.isEmpty) return null;
  final intro = _timeIntro.contains(tail.first);
  if (!intro && numberAt(tail) == null) return null;
  if (!intro && !tail.contains('uhr') && !tail.contains('bis')) return null;
  final spec = intro ? tail.sublist(1) : tail;
  final window = _window(spec);
  if (window == null) {
    // Still being said: nothing yet. Else the hours were not understood.
    final unfinished = spec.isEmpty || spec.last == 'bis' || (!spec.contains('bis') && _clock(spec) != null);
    return unfinished ? null : const TimeNotHeard();
  }
  final v = n.value;
  if (v < 10 || v > 130 || v % 10 != 0) return const RejectedLimit();
  return SetLimit(v, window);
}

/// "Uhrzeit 6 bis 22" as a sentence of its own, after "Tempo" ... "80". It
/// counts only with the word "Uhrzeit"; whether a limit was just set is for
/// the microphone to decide.
VoiceCommand? _hoursOnly(List<String> all) {
  final words = [
    for (final x in all)
      if (!_filler.contains(x)) x == 'minus' ? 'bis' : x,
  ];
  if (words.isNotEmpty && _timeIntro.contains(words.first)) words.removeAt(0);
  final w = _window(words);
  return w == null ? null : AddHours(w);
}

/// "30 von 7 bis 20 Uhr" without "Tempo", as the plate under the sign reads.
/// Nothing but a real limit with whole hours up to "Uhr" counts, so that a
/// number in talk stays talk.
VoiceCommand? _bareTimedLimit(List<String> all) {
  final words = _signMarks.contains(all.first) ? all.sublist(1) : all;
  final n = numberAt(words);
  if (n == null || n.used >= words.length) return null;
  if (!_timeIntro.contains(words[n.used]) || !words.contains('bis') || words.last != 'uhr') return null;
  final limit = _timedLimit(words);
  return limit is SetLimit ? limit : null;
}
