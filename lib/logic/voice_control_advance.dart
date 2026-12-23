part of 'voice_control.dart';

/// "Tempo 70 in 300 Meter", "Ampel voraus", and the sentences that did not
/// come out: nothing is spoken, the banner and the picture show it.
extension VoiceControlAdvance on VoiceControl {
  /// "Nicht verstanden" stays a little longer: the words must be read.
  static const unclearFor = Duration(seconds: 4);

  /// An input of one word may come again as the whole sentence: "Baustelle"
  /// ... "in 1500 Meter". Then the first input is taken back, once.
  Future<void> _takeBackFirstPart(String sentence) async {
    final first = _firstPart;
    _firstPart = null;
    if (first == null || _now().difference(first.at) > VoiceControl.numberWait) return;
    if (!sentence.trim().toLowerCase().startsWith(first.text) || _actions.inputs != first.inputs) return;
    if (_actions.canUndo) await _actions.undo();
  }

  /// Notes the input just made, for [_takeBackFirstPart].
  void _noteFirstPart(String sentence) =>
      _firstPart = (text: sentence.trim().toLowerCase(), at: _now(), inputs: _actions.inputs);

  String _nameOf(VoiceCommand what) => switch (what) {
        SetLimit(:final kmh, :final window) => LengthTexts.limitName(kmh, window?.label),
        LiftLimit() => 'Tempolimit Ende',
        StartTown() => 'Ortschaft',
        EndTown() => 'Ortschaft Ende',
        ReportSigns(:final kinds) => kinds.map((k) => k.label).join(', '),
        _ => 'Schild',
      };

  Future<void> _advance(Advance command) async {
    if (command.tooFar) return _show(AheadVoiceTexts.roadworksAheadTooFar);
    final meters = command.meters ?? _actions.defaultAhead();
    final what = command.what;
    if (what is StartRoadworks) return _worksAhead(meters, false, what.kmh);
    final spokenAt = _spokenAt;
    final name = _nameOf(what);
    final dist = AheadVoiceTexts.shortDistance(meters);
    final understood = command.meters == null
        ? AheadVoiceTexts.bannerGuess(name, dist)
        : AheadVoiceTexts.banner(name, dist);
    if (what is ReportSigns) {
      final game = _actions.game;
      await game.load();
      if (!game.on) return;
      final at = _actions.routePointAhead(meters, spokenAt: spokenAt);
      if (at != null) {
        final added = await game.add(what.kinds, at.at, at.bearing);
        if (added.fresh.isEmpty) return _show(GameTexts.already);
        _actions.remember(() async => game.takeBack(added.fresh), moveBack: (_) => false);
        _cueOf(CueKind.sign, null, what.kinds.first);
        return _show(understood);
      }
      final plan = _actions.planAhead(PlanKind.signs, meters,
          signs: what.kinds, spokenAt: spokenAt, heard: '$name, in $dist', when: _now());
      return _show(plan == null ? GameTexts.noPosition : AheadVoiceTexts.pending(name));
    }
    final (kind, kmh, window) = switch (what) {
      SetLimit(:final kmh, :final window) => (PlanKind.limit, kmh, window),
      LiftLimit() => (PlanKind.liftLimit, null, null),
      StartTown() => (PlanKind.town, null, null),
      _ => (PlanKind.townEnd, null, null),
    };
    AheadPlan? plan;
    unawaited(_game.score('ahead $name', () => plan = _actions.planAhead(kind, meters,
        kmh: kmh, window: window, spokenAt: spokenAt, heard: '$name, in $dist', when: _now()),
        spokenAt: spokenAt));
    if (plan == null) return _show(GameTexts.noPosition);
    _cueOf(switch (kind) {
      PlanKind.limit => CueKind.limit,
      PlanKind.liftLimit => CueKind.liftLimit,
      PlanKind.town => CueKind.town,
      _ => CueKind.townEnd,
    }, kmh);
    _show(_actions.hasRoute ? understood : AheadVoiceTexts.pending(name));
  }

  /// A sentence with a command word that no command came out of: shown with
  /// what was heard, and given to the trip log. Other talk stays silent.
  void _unclear(String sentence, {required bool hinted}) {
    // A command comes first: "ich fuhr Tempo 40 heute" is talk, not a try.
    final words = sentence.trim().split(RegExp(r'\s+'));
    final lead = words.length > 1 && const {'bitte', 'jetzt', 'hier', 'noch', 'also', 'ja', 'mal'}.contains(words.first.toLowerCase());
    if (words.length > 10 || !hasCommandWord(words[lead ? 1 : 0])) return;
    if (!hinted) _show(AheadVoiceTexts.notUnderstoodBanner(sentence.trim()), unclear: true);
    _actions.unclear(sentence.trim(), _now(), spokenAt: _spokenAt);
  }
}
