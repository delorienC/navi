import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/speech_listener.dart';
import '../texts.dart';
import 'listen_health.dart';
import '../texts_game.dart';
import '../texts_length.dart';
import 'game/sign_kind.dart';
import '../texts_mic.dart';
import '../texts_signs.dart';
import '../texts_voice_ahead.dart';
import '../texts_test_call.dart';
import '../texts_timed.dart';
import 'ahead_plans.dart';
import 'drive_actions.dart';
import 'echo_guard.dart';
import 'game/game_voice.dart';
import 'own_limit.dart';
import 'placed_entry.dart';
import 'road_report.dart';
import 'test_call_run.dart';
import 'time_window.dart';
import 'voice_cue.dart';
import '../texts_town.dart';
import 'voice_command.dart';

part 'voice_control_advance.dart';
part 'voice_control_inputs.dart';
part 'voice_control_length.dart';
part 'voice_control_signs.dart';
part 'voice_control_test_call.dart';
part 'voice_control_waits.dart';

/// What the microphone indicator shows.
enum MicState { off, listening, hearing }

/// How switching the microphone on ended.
enum MicResult { on, denied, unavailable }

/// The microphone mode: listens without end, turns finished sentences into
/// commands, makes the same inputs as the buttons and confirms them with a
/// short banner and the picture on the map. Only the test announcement and the
/// microphone itself are spoken: a spoken answer to every input would keep the
/// microphone from hearing the next one.
class VoiceControl extends ChangeNotifier {
  final SpeechListener _listener;
  final DriveActions _actions;
  final void Function(String text) _say;
  final DateTime Function() _now;
  final EchoGuard? _echo;

  late final _game = GameVoice(_actions, _show, _now, (s) => _cueOf(CueKind.sign, null, s))
    ..onPlaced = (signs, meters) => _place(
      signs.map((s) => s.kind.label).join(', '),
      signs.first.at,
      meters,
      kinds: [for (final s in signs) s.kind],
    );

  /// The same sentence within this time counts once.
  static const sameSentenceWithin = Duration(seconds: 3);

  /// How long the "understood" banner stays.
  static const bannerFor = Duration(seconds: 3);

  /// The hint "number not understood" comes at most this often.
  static const numberHintEvery = Duration(seconds: 10);

  /// How long the rest may come after the first word: "Tempo" ... "80". Many
  /// drivers wait until the microphone turns green before they go on.
  static const numberWait = Duration(seconds: 6);

  /// The hours may follow the limit just said: "Tempo" - "80" - "Uhrzeit 6 bis 22".
  static const hoursWait = Duration(seconds: 20);
  DateTime? _limitAt; // the last input was a limit, said then
  bool _hoursOpen = false;

  /// The limit or sign that a length said alone belongs to.
  ({DateTime at, bool limit, bool Function(int meters) set})? _lengthTarget;

  /// The signs said last, and when the driver began to say them.
  ({List<SignKind> kinds, DateTime? at, DateTime said})? _lastSigns;

  /// Runs while what follows [_firstWord] is awaited.
  Timer? _waitTimer;
  String _firstWord = '';
  ({String text, DateTime at, int inputs, DateTime? spoken})?
  _firstPart; // the last input, for "Baustelle" ... "in 1500 Meter"

  /// The test announcement of the button.
  final testRun = TestCallRun();
  bool _testTurnedOn = false;
  DateTime? _lastNumberHint;
  bool _on = false;
  bool _hearing = false;

  /// When the driver began to speak; the car has driven on since.
  DateTime? _speechAt;
  DateTime? _firstSpokenAt; // when the word of [_firstWord] began
  String? _banner;
  String? _joined; // the banner so far while several inputs of one sentence run
  bool _joining = false;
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
  MicState get state => !_on ? MicState.off : (_hearing || _waitTimer != null ? MicState.hearing : MicState.listening);

  /// "Verstanden: ..." for a moment after a command, else null.
  String? get banner => _banner;

  /// The banner says that a sentence was not understood: another colour.
  bool get bannerUnclear => _banner != null && _bannerUnclear;
  bool _bannerUnclear = false;

  /// The last understood command, for the picture on the map; null before.
  VoiceCue? get cue => _cue;

  /// How long [placed] stays.
  static const placedFor = Duration(seconds: 10);
  PlacedEntry? _placed;
  Timer? _placedTimer;
  int _placedCount = 0;

  /// What "minus ... Meter" has just put where, else null.
  PlacedEntry? get placed => _placed;

  /// Why the microphone is off against the driver's wish, else null.
  String? get problem => _problem;

  /// The microphone is on but hears nothing: why, and the error of the phone.
  ({MicTrouble why, String error})? get trouble => _on ? _trouble : null;
  ({MicTrouble why, String error})? _trouble;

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
    _trouble = null;
    _listener.onTrouble = (why, error) {
      _trouble = why == null ? null : (why: why, error: error);
      _changed();
    };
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
    _stopWait();
    _clearBanner();
    await _listener.stop();
    if (announce) _say(MicTexts.offAnnouncement);
    _changed();
  }

  void _fail(String text) {
    _on = false;
    _hearing = false;
    _stopWait();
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
    final several = testRun.waiting ? null : severalCommands(sentence);
    if (several != null) return _runSeveral(several, sentence);
    var command = parseVoiceCommand(sentence);
    if (command == null && hasCommandWord(sentence)) {
      for (final alt in alternates) {
        command = parseVoiceCommand(alt);
        if (command != null) break;
      }
    }
    if (testRun.waiting && command is! TestCall) return; // only the test word counts
    if (command == null && (isLimitWordAlone(sentence) || (_actions.game.on && isSignWordAlone(sentence)))) {
      return _awaitRest(sentence);
    }
    // "Schild" ... "Ampel" is the warning sign, though "Ampel" alone is a command.
    if (_waitTimer != null && (command == null || (command is ReportSigns && isSignWordAlone(_firstWord)))) {
      for (final s in [sentence, ...alternates]) {
        final whole = parseVoiceCommand('$_firstWord $s');
        if (whole == null) continue;
        command = whole;
        _speechAt = _firstSpokenAt ?? _speechAt; // "Schild" was the beginning
        break;
      }
    }
    if (command != null) _stopWait();
    if (command == null) {
      _unclear(sentence, hinted: _hintNumber(sentence));
      return;
    }
    if (_repeated('$command', sentence)) return;
    if (command is Advance ||
        command is RoadworksAhead ||
        command is ExitLimit ||
        command is RemoveLimit ||
        command is RemoveTown ||
        command is SetBack ||
        (command is RemoveSign && command.absent) ||
        _completesSign(command))
      await _takeBackFirstPart(sentence);
    final before = _actions.inputs;
    await _actions.heardFrom(sentence, () => _run(command!));
    _noteFirstPart(sentence, before);
  }

  /// The same sentence with the same meaning came just now.
  bool _repeated(String command, String sentence) {
    final key = '$command ${sentence.trim().toLowerCase()}';
    final at = _now(), before = _lastAt;
    if (_lastText == key && before != null && at.difference(before) < sameSentenceWithin) return true;
    _lastText = key;
    _lastAt = at;
    return false;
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

  Future<void> _run(VoiceCommand command) async {
    final at = _limitAt;
    _hoursOpen = at != null && _now().difference(at) <= hoursWait;
    _limitAt = null; // any other input closes the wait for hours
    if (command is! AddHours && command is! Lasting) _lengthTarget = null;
    switch (command) {
      case AddHours(:final window):
        _hoursOnly(window);
      case TestCall(:final clear):
        _answerTest(clear: clear);
      case SetBack(:final sign, :final meters):
        await _setBack(sign, meters);
      case RejectedLimit():
        _show(MicTexts.rejectedLimit);
      case UndoLast():
        final points = _actions.game.points;
        final done = await _actions.undo();
        _show(
          !done
              ? MicTexts.nothingToUndo
              : _actions.game.points < points
              ? GameTexts.undoneBanner
              : MicTexts.heardUndo,
        );
      case TimeNotHeard():
        _show(TimedTexts.notHeardBanner);
      case SetGame(:final on):
        await _game.setOn(on);
      case ReportSigns():
        await _signsInput(command);
      case Lasting():
        await _lasting(command);
      case RemoveSign():
        await _game.remove(command);
      case TooFarBack(:final alone):
        await _game.tooFar(alone: alone);
      case SetLimit(:final kmh, :final window):
        _limitInput(kmh, window);
      case LiftLimit():
        unawaited(_game.score('limit end', () => _actions.setLimit(liftSign)));
        _cueOf(CueKind.liftLimit);
        _confirm(LengthTexts.limitEnd);
      case StartTown():
        unawaited(_game.score('town', _actions.startTown));
        _cueOf(CueKind.town);
        _show(TownTexts.pillStart);
      case EndTown():
        unawaited(_game.score('town end', _actions.endTown));
        _cueOf(CueKind.townEnd);
        _show(TownTexts.pillEnd);
      case StartRoadworks(:final kmh):
        unawaited(_game.score('works $kmh', () => _actions.startRoadworks(kmh)));
        _cueOf(CueKind.roadworks, kmh);
        _confirm(kmh == null ? Texts.roadworks : '${Texts.roadworks} $kmh');
      case EndRoadworks():
        unawaited(_game.score('works end', _actions.endRoadworks));
        _cueOf(CueKind.roadworksEnd);
        _confirm(Texts.roadworksEnd);
      case ReportClosure():
        _actions.block(ReportKind.closure);
        _cueOf(CueKind.closure);
        _confirm(Texts.actionClosure);
      case ReportJam():
        _actions.block(ReportKind.jam);
        _cueOf(CueKind.jam);
        _confirm(Texts.jam);
      case ExitLimit():
        _exit(command);
      case RemoveLimit() || RemoveTown():
        _removeRemembered(command);
      case Advance():
        await _advance(command);
      case RoadworksAhead(:final meters, :final tooFar, :final kmh):
        _worksAhead(meters, tooFar, kmh);
      case RoadworksGone():
        final before = _actions.inputs;
        if (_actions.roadworksGone()) {
          _show(AheadVoiceTexts.roadworksGoneBanner);
          unawaited(_game.correction(before));
        } else {
          _show(AheadVoiceTexts.roadworksNoneBanner);
        }
    }
  }

  void _cueOf(CueKind kind, [int? kmh, SignKind? sign]) => _cue = VoiceCue(++_cueCount, kind, kmh, sign);

  void _confirm(String what) => _show(MicTexts.heardBanner(what));

  void _show(String text, {bool unclear = false, Duration? stays}) {
    _bannerUnclear = unclear;
    _banner = _joining && _joined != null ? MicTexts.joined(_joined!, text) : text;
    if (_joining) _joined = _banner;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(stays ?? (unclear ? VoiceControlAdvance.unclearFor : bannerFor), () {
      _banner = null;
      _changed();
    });
    _changed();
  }

  void _clearBanner() {
    _bannerTimer?.cancel();
    _banner = null;
  }

  void _place(String name, LatLng at, int meters, {List<SignKind> kinds = const [], int? kmh}) {
    _placed = PlacedEntry(++_placedCount, name, at, meters, kinds: kinds, kmh: kmh);
    _placedTimer?.cancel();
    _placedTimer = Timer(placedFor, () {
      _placed = null;
      _changed();
    });
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopWait();
    _bannerTimer?.cancel();
    _placedTimer?.cancel();
    testRun.dispose();
    _listener.stop();
    super.dispose();
  }
}
