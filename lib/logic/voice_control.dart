import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/speech_listener.dart';
import '../texts_mic.dart';
import '../texts_voice_ahead.dart';
import '../texts_test_call.dart';
import '../texts_timed.dart';
import 'drive_actions.dart';
import 'echo_guard.dart';
import 'own_limit.dart';
import 'road_report.dart';
import 'test_call_run.dart';
import 'voice_cue.dart';
import '../texts_town.dart';
import 'voice_command.dart';

/// What the microphone indicator shows.
enum MicState { off, listening, hearing }

/// How switching the microphone on ended.
enum MicResult { on, denied, unavailable }

/// The microphone mode: listens without end, turns finished sentences into
/// commands, makes the same inputs as the buttons and confirms them by voice
/// and with a short banner. What is not a command is ignored without a sound.
class VoiceControl extends ChangeNotifier {
  final SpeechListener _listener;
  final DriveActions _actions;
  final void Function(String text) _say;
  final DateTime Function() _now;
  final EchoGuard? _echo;

  /// The same sentence within this time counts once.
  static const sameSentenceWithin = Duration(seconds: 3);

  /// How long the "understood" banner stays.
  static const bannerFor = Duration(seconds: 3);

  /// The hint "number not understood" comes at most this often.
  static const numberHintEvery = Duration(seconds: 10);

  /// How long the number may come after the word: "Tempo" ... "80". Many
  /// drivers wait until the microphone turns green before they go on.
  static const numberWait = Duration(seconds: 6);

  /// Runs while the number of [_limitWord] is awaited.
  Timer? _numberTimer;
  String _limitWord = '';

  /// The test announcement of the button.
  final testRun = TestCallRun();
  bool _testTurnedOn = false;
  DateTime? _lastNumberHint;
  bool _on = false;
  bool _hearing = false;

  /// When the driver began to speak; the car has driven on since.
  DateTime? _speechAt;
  String? _banner;
  String? _problem;
  VoiceCue? _cue;
  int _cueCount = 0;
  String? _lastText;
  DateTime? _lastAt;
  Timer? _bannerTimer;
  bool _disposed = false;

  VoiceControl({
    required SpeechListener listener,
    required DriveActions actions,
    required void Function(String text) say,
    DateTime Function()? now,
    EchoGuard? echo,
  }) : _echo = echo, // ignore: prefer_initializing_formals
       _listener = listener, // ignore: prefer_initializing_formals
       _actions = actions, // ignore: prefer_initializing_formals
       _say = say, // ignore: prefer_initializing_formals
       _now = now ?? DateTime.now;

  bool get on => _on;
  MicState get state => !_on ? MicState.off : (_hearing || _numberTimer != null ? MicState.hearing : MicState.listening);

  /// "Verstanden: ..." for a moment after a command, else null.
  String? get banner => _banner;

  /// The last understood command, for the picture on the map; null before.
  VoiceCue? get cue => _cue;

  /// Why the microphone is off against the driver's wish, else null.
  String? get problem => _problem;

  /// The driver dismissed the notice why the microphone is off.
  void dismissProblem() {
    if (_problem == null) return;
    _problem = null;
    _changed();
  }

  Future<bool> hasPermission() => _listener.hasPermission();

  Future<MicResult> enable({bool announce = true}) async {
    if (_on) return MicResult.on;
    _problem = null;
    final started = await _listener.start(
      onSentence: handle,
      onHearing: (h) {
        if (_hearing == h) return;
        _hearing = h;
        if (h) _speechAt = _now();
        _changed();
      },
      onFailure: () => _fail(MicTexts.failedBanner),
    );
    if (started != ListenStart.ok) {
      final denied = started == ListenStart.denied;
      _problem = denied ? MicTexts.deniedBanner : MicTexts.unavailable;
      _changed();
      return denied ? MicResult.denied : MicResult.unavailable;
    }
    _on = true;
    if (announce) _say(MicTexts.onAnnouncement);
    _changed();
    return MicResult.on;
  }

  Future<void> disable({bool announce = true}) async {
    if (!_on) return;
    _on = false;
    _hearing = false;
    _stopNumberWait();
    _clearBanner();
    await _listener.stop();
    if (announce) _say(MicTexts.offAnnouncement);
    _changed();
  }

  void _fail(String text) {
    _on = false;
    _hearing = false;
    _stopNumberWait();
    _problem = text;
    _listener.stop();
    _changed();
  }

  /// A finished sentence from the recognition, with what else the recogniser
  /// thought it heard: if the sentence has a command word but is no command,
  /// the first other reading that is one counts.
  Future<void> handle(String sentence, {List<String> alternates = const []}) async {
    if (!_on) return;
    if (_echo?.isEcho(sentence) ?? false) return; // Navi's own voice, never a command
    var command = parseVoiceCommand(sentence);
    if (command == null && hasCommandWord(sentence)) {
      for (final alt in alternates) {
        command = parseVoiceCommand(alt);
        if (command != null) break;
      }
    }
    if (testRun.waiting && command is! TestCall) return; // only the test word counts
    if (command == null && isLimitWordAlone(sentence)) return _awaitNumber(sentence);
    if (command == null && _numberTimer != null) {
      for (final s in [sentence, ...alternates]) {
        if ((command = parseVoiceCommand('$_limitWord $s')) != null) break;
      }
    }
    if (command != null) _stopNumberWait();
    if (command == null) {
      _hintNumber(sentence);
      return;
    }
    final key = '$command ${sentence.trim().toLowerCase()}';
    final at = _now();
    if (_lastText == key && _lastAt != null && at.difference(_lastAt!) < sameSentenceWithin) return;
    _lastText = key;
    _lastAt = at;
    await _run(command);
  }

  /// "Tempo" alone: the number may follow. If it does not, the hint comes.
  void _awaitNumber(String word) {
    _limitWord = word;
    _numberTimer?.cancel();
    _numberTimer = Timer(numberWait, () {
      _stopNumberWait();
      _hintNumber(word);
      _changed();
    });
    _changed();
  }

  void _stopNumberWait() {
    _numberTimer?.cancel();
    _numberTimer = null;
  }

  /// A command word of the limit without a number: say so, once in a while.
  void _hintNumber(String sentence) {
    if (!limitWordWithoutValue(sentence)) return;
    final at = _now();
    if (_lastNumberHint != null && at.difference(_lastNumberHint!) < numberHintEvery) return;
    _lastNumberHint = at;
    _say(MicTexts.numberNotHeardSpoken);
    _show(MicTexts.numberNotHeardBanner);
  }

  /// The button: Navi waits for "Testansage". A switched-off microphone is
  /// switched on for it and off again after.
  Future<void> startTestCall() async {
    if (testRun.waiting) return;
    _testTurnedOn = false;
    if (!_on) {
      if (await enable(announce: false) != MicResult.on) return;
      _testTurnedOn = true;
    }
    testRun.begin(() => _answerTest(clear: false));
  }

  void _answerTest({required bool clear}) {
    testRun.finish(positive: clear);
    final text = clear ? TestCallTexts.positive : TestCallTexts.negative;
    _say(text);
    if (clear) {
      _show(text);
    } else {
      _problem = text; // the red pill stays until tapped
      _changed();
    }
    if (_testTurnedOn) {
      _testTurnedOn = false;
      unawaited(disable(announce: false));
    }
  }

  Future<void> _run(VoiceCommand command) async {
    switch (command) {
      case TestCall(:final clear):
        _answerTest(clear: clear);
      case SetBack(:final sign, :final meters):
        _setBack(sign, meters);
      case RejectedLimit():
        _say(MicTexts.rejectedLimit);
      case UndoLast():
        final done = await _actions.undo();
        _say(done ? MicTexts.undone : MicTexts.nothingToUndo);
        if (done) _show(MicTexts.heardUndo);
      case TimeNotHeard():
        _announce(TimedTexts.notHeardSpoken, TimedTexts.notHeardBanner);
      case SetLimit(:final kmh, :final window):
        _actions.setLimit(kmh, window: window);
        _cueOf(CueKind.limit, kmh);
        if (window == null) {
          _confirm('Tempolimit $kmh');
        } else if (window.contains(_now())) {
          _announce(TimedTexts.spoken(kmh, window), TimedTexts.banner(kmh, window));
        } else {
          _announce(TimedTexts.nowOffSpoken(kmh), TimedTexts.nowOffBanner(kmh, window));
        }
      case LiftLimit():
        _actions.setLimit(liftSign);
        _cueOf(CueKind.liftLimit);
        _confirm('Tempolimit Ende');
      case StartTown():
        _actions.startTown();
        _cueOf(CueKind.town);
        _announce(TownTexts.startSpoken, TownTexts.pillStart);
      case EndTown():
        _actions.endTown();
        _cueOf(CueKind.townEnd);
        _announce(TownTexts.endSpoken, TownTexts.pillEnd);
      case StartRoadworks(:final kmh):
        _actions.startRoadworks(kmh);
        _cueOf(CueKind.roadworks, kmh);
        _confirm(kmh == null ? 'Baustelle' : 'Baustelle $kmh');
      case EndRoadworks():
        _actions.endRoadworks();
        _cueOf(CueKind.roadworksEnd);
        _confirm('Baustelle Ende');
      case ReportClosure():
        _actions.block(ReportKind.closure);
        _cueOf(CueKind.closure);
        _confirm('Sperre');
      case ReportJam():
        _actions.block(ReportKind.jam);
        _cueOf(CueKind.jam);
        _confirm('Stau');
      case RoadworksAhead(:final meters, :final tooFar):
        _worksAhead(meters, tooFar);
      case RoadworksGone():
        if (_actions.roadworksGone()) {
          _show(AheadVoiceTexts.roadworksGoneBanner);
        } else {
          _announce(AheadVoiceTexts.roadworksNoneSpoken, AheadVoiceTexts.roadworksNoneBanner);
        }
    }
  }

  void _worksAhead(int meters, bool tooFar) {
    if (tooFar) return _announce(AheadVoiceTexts.roadworksAheadTooFarSpoken, AheadVoiceTexts.roadworksAheadTooFar);
    final spokenAt = _speechAt != null && _now().difference(_speechAt!) < numberWait ? _speechAt : null;
    switch (_actions.roadworksAhead(meters, spokenAt: spokenAt)) {
      case AheadResult.marked:
        _cueOf(CueKind.roadworks);
        _announce(AheadVoiceTexts.roadworksAheadSpoken(meters), AheadVoiceTexts.roadworksAheadBanner(meters));
      case AheadResult.noted:
        _cueOf(CueKind.roadworks);
        _announce(AheadVoiceTexts.roadworksAheadNoRouteSpoken, AheadVoiceTexts.roadworksAheadNoRouteBanner(meters));
      case AheadResult.none:
        break;
    }
  }

  /// The driver set a limit and drove on: old remembered values on the stretch
  /// driven were removed. The notice comes only when something was removed.
  void replacedNotice(int kmh) => !_on ? null : _announce(AheadVoiceTexts.limitChangedSpoken(kmh), AheadVoiceTexts.limitChangedBanner(kmh));

  /// The sign stood [meters] before the place where the driver began to speak.
  void _setBack(VoiceCommand? sign, int meters) {
    final began = _speechAt;
    final spokenAt = began != null && _now().difference(began) < numberWait ? began : null;
    void place(void Function() set) => _actions.placedBack(meters, set, spokenAt: spokenAt);
    final (String spoken, String shown) = switch (sign) {
      SetLimit(:final kmh, :final window) =>
        ('$kmh gespeichert', window == null ? 'Tempo $kmh' : 'Tempo $kmh, ${window.label} Uhr'),
      LiftLimit() => ('Ende gespeichert', 'Tempolimit Ende'),
      StartTown() => ('50 gilt', 'Ortschaft'),
      EndTown() => ('Ende gespeichert', 'Ortschaft Ende'),
      _ => ('Gespeichert', 'Schild'),
    };
    switch (sign) {
      case SetLimit(:final kmh, :final window):
        place(() => _actions.setLimit(kmh, window: window));
        _cueOf(CueKind.limit, kmh);
      case LiftLimit():
        place(() => _actions.setLimit(liftSign));
        _cueOf(CueKind.liftLimit);
      case StartTown():
        place(_actions.startTown);
        _cueOf(CueKind.town);
      case EndTown():
        place(_actions.endTown);
        _cueOf(CueKind.townEnd);
      default:
        if (!_actions.moveBack(meters)) return;
    }
    _say(MicTexts.savedBack(spoken, meters));
    _show(MicTexts.heardBack(shown, meters));
  }

  void _cueOf(CueKind kind, [int? kmh]) => _cue = VoiceCue(++_cueCount, kind, kmh);

  void _announce(String spoken, String shown) {
    _say(spoken);
    _show(shown);
  }

  void _confirm(String what) {
    _say(MicTexts.saved(what));
    _show(MicTexts.heardBanner(what));
  }

  void _show(String text) {
    _banner = text;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(bannerFor, () {
      _banner = null;
      _changed();
    });
    _changed();
  }

  void _clearBanner() {
    _bannerTimer?.cancel();
    _banner = null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopNumberWait();
    _bannerTimer?.cancel();
    testRun.dispose();
    _listener.stop();
    super.dispose();
  }
}
