import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/speech_listener.dart';
import '../texts_mic.dart';
import 'drive_actions.dart';
import 'echo_guard.dart';
import 'own_limit.dart';
import 'road_report.dart';
import 'voice_cue.dart';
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

  bool _on = false;
  bool _hearing = false;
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
  MicState get state => !_on ? MicState.off : (_hearing ? MicState.hearing : MicState.listening);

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

  Future<MicResult> enable() async {
    if (_on) return MicResult.on;
    _problem = null;
    final started = await _listener.start(
      onSentence: handle,
      onHearing: (h) {
        if (_hearing == h) return;
        _hearing = h;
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
    _say(MicTexts.onAnnouncement);
    _changed();
    return MicResult.on;
  }

  Future<void> disable({bool announce = true}) async {
    if (!_on) return;
    _on = false;
    _hearing = false;
    _clearBanner();
    await _listener.stop();
    if (announce) _say(MicTexts.offAnnouncement);
    _changed();
  }

  void _fail(String text) {
    _on = false;
    _hearing = false;
    _problem = text;
    _listener.stop();
    _changed();
  }

  /// A finished sentence from the recognition.
  Future<void> handle(String sentence) async {
    if (!_on) return;
    if (_echo?.muted ?? false) return; // Navi's own voice, never a command
    final command = parseVoiceCommand(sentence);
    if (command == null) return;
    final key = sentence.trim().toLowerCase();
    final at = _now();
    if (_lastText == key && _lastAt != null && at.difference(_lastAt!) < sameSentenceWithin) return;
    _lastText = key;
    _lastAt = at;
    await _run(command);
  }

  Future<void> _run(VoiceCommand command) async {
    switch (command) {
      case RejectedLimit():
        _say(MicTexts.rejectedLimit);
      case UndoLast():
        final done = await _actions.undo();
        _say(done ? MicTexts.undone : MicTexts.nothingToUndo);
        if (done) _show(MicTexts.heardUndo);
      case SetLimit(:final kmh):
        _actions.setLimit(kmh);
        _cueOf(CueKind.limit, kmh);
        _confirm('Tempolimit $kmh');
      case LiftLimit():
        _actions.setLimit(liftSign);
        _cueOf(CueKind.liftLimit);
        _confirm('Tempolimit Ende');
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
    }
  }

  void _cueOf(CueKind kind, [int? kmh]) => _cue = VoiceCue(++_cueCount, kind, kmh);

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
    _bannerTimer?.cancel();
    _listener.stop();
    super.dispose();
  }
}
