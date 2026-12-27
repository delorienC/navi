import 'voice_command.dart';

/// Turns the recogniser's results into sentences. Google's recogniser (on
/// many phones and in the emulator) never marks a result as final, and it
/// adds every new word to the same text while one listening runs. So a
/// sentence is taken when the words stop changing for a moment ([settled]) or
/// the listening ends ([ended]); only the words after the last taken ones count.
///
/// A sentence can be cut too early: "Tempolimit 5" settles, then the
/// recogniser goes on with "Tempolimit 50"; or "Tempolimit" settles and "50"
/// follows. Then the new sentence is the whole phrase again, not the rest.
class SentenceCollector {
  String _words = '';
  String _taken = '';

  /// Where the last taken sentence began inside the words.
  int _takenFrom = 0;

  /// How long the words must stay the same to count as said.
  static const settleAfter = Duration(milliseconds: 1000);

  /// Words after which more is still to come: "Tempolimit" ... "50",
  /// "Tempo 80 minus" ... "20 Meter".
  static final _wantsValue = RegExp(
    r'((für|tempolimits?|tempo|limits?|geschwindigkeit|baustelle|ausfahrt|abfahrt|minus|uhrzeit|von|bis|zwischen|'
    r'(?:uhrzeit|von|zwischen) \S+(?: uhr)?|[-–−]|minus \S+)|'
    r'(^| )(digitale?|schild|schilder|verkehrsschild|verkehrschild|korrektur(,? (?!löschen|weg|entfernen)\S+){0,4}))$',
  );

  /// A result came in. Returns the new words if the recogniser says final.
  String? result(String words, {required bool isFinal}) {
    final w = words.trim();
    if (w.isNotEmpty) _words = w;
    if (!isFinal) return null;
    final fresh = _fresh();
    _reset();
    return fresh;
  }

  /// The words did not change for [settleAfter]: the new ones, once.
  String? settled() {
    final fresh = _fresh();
    _remember();
    return fresh;
  }

  /// The listening ended: the new words not yet taken, then start over.
  String? ended() {
    final fresh = _fresh();
    _reset();
    return fresh;
  }

  void _reset() {
    _words = '';
    _taken = '';
    _takenFrom = 0;
  }

  void _remember() {
    if (_words == _taken) return;
    _takenFrom = _taken.isNotEmpty && _words.startsWith(_taken) && _continues() ? _takenFrom : _freshStart();
    _taken = _words;
  }

  /// The new words continue the taken ones in the middle of a word ("5" ->
  /// "50"), or the taken ones ended in a word that still wants a value.
  bool _continues() {
    if (_words == _taken || !_words.startsWith(_taken)) return false;
    final next = _words.substring(_taken.length);
    final midWord = !next.startsWith(' ');
    return midWord ||
        _wantsValue.hasMatch(_taken.toLowerCase()) ||
        _continuesSigns(next) ||
        _completesLength(next) ||
        _completesAdvance(next) ||
        _completesBack(next) ||
        _completesTownEnd(next) ||
        _completesHours(next);
  }

  /// "Schild Wild 800" ... "Meter": only together it is a length.
  bool _completesLength(String next) =>
      parseVoiceCommand(next) == null && parseVoiceCommand(_words.substring(_takenFrom)) is Lasting;

  /// "Tempo 70" ... "in 30 Meter", "Ampel" ... "voraus": only together it is ahead.
  bool _completesAdvance(String next) {
    if (parseVoiceCommand(next) != null) return false;
    final whole = parseVoiceCommand(_words.substring(_takenFrom));
    return whole is Advance ||
        whole is RoadworksAhead ||
        whole is ExitLimit ||
        whole is RemoveLimit ||
        whole is RemoveSign ||
        whole is RemoveTown; // "Tempo 60" ... "rechts"
  }

  /// "Ortschaft" ... "minus 200" without "Meter": only together it is a command.
  bool _completesBack(String next) =>
      parseVoiceCommand(next) == null && parseVoiceCommand(_words.substring(_takenFrom)) is SetBack;

  /// "Ende" ... "Ortschaft": the second word alone would begin a town.
  bool _completesTownEnd(String next) =>
      _taken.substring(_takenFrom).trim().toLowerCase() == 'ende' &&
      parseVoiceCommand(_words.substring(_takenFrom)) is EndTown;

  /// "30" ... "von 7 bis 20 Uhr", "Kinder 30 von 7 bis 20" ... "Uhr": only
  /// together it is a limit. What was a command already is not done again.
  bool _completesHours(String next) {
    final taken = _taken.substring(_takenFrom);
    if (parseVoiceCommand(next) != null || parseVoiceCommand(taken) != null) return false;
    final whole = _words.substring(_takenFrom);
    bool timed(VoiceCommand? c) => c is SetLimit && c.window != null;
    return timed(parseVoiceCommand(whole)) || (severalCommands(whole)?.any(timed) ?? false);
  }

  /// "Schild Ampel" ... "Vorfahrtsstraße", or "rechts vor links" ... "Schild":
  /// the signs belong together.
  bool _continuesSigns(String next) {
    final taken = _taken.substring(_takenFrom);
    final command = parseVoiceCommand(taken);
    if (command == null) return isSignWordAlone(next);
    if (command is! ReportSigns) return false;
    // "Schild Ampel" ... "Schild Stopp", "Zurück": the next one, on its own.
    if (parseVoiceCommand(next) is! ReportSigns? ||
        (parseVoiceCommand(next) != null && next.toLowerCase().contains('schild'))) {
      return false;
    }
    final whole = parseVoiceCommand(_words.substring(_takenFrom));
    // "Ampel" ... "Schild Vorfahrt": the lights stay what they were, no more.
    if (whole is! ReportSigns || whole == command) return false;
    return command.kinds.every(whole.kinds.contains) || whole.completes(command);
  }

  int _freshStart() => _taken.isNotEmpty && _words.startsWith(_taken) ? _taken.length : 0;

  String? _fresh() {
    final String rest;
    if (_taken.isEmpty || !_words.startsWith(_taken)) {
      rest = _words == _taken ? '' : _words;
    } else if (_words == _taken) {
      rest = '';
    } else if (_continues()) {
      rest = _words.substring(_takenFrom); // the correction: the whole phrase again
    } else {
      rest = _words.substring(_taken.length).trim();
    }
    return rest.trim().isEmpty ? null : rest.trim();
  }
}
