part of 'voice_control.dart';

/// "Tempo 70 in 300 Meter", "Ampel voraus", and the sentences that did not
/// come out: nothing is spoken, the banner and the picture show it.
extension VoiceControlAdvance on VoiceControl {
  /// "Nicht verstanden" stays a little longer: the words must be read.
  static const unclearFor = Duration(seconds: 4);

  /// Longer: nothing else shows that the exit is noted.
  static const exitFor = Duration(seconds: 8);

  /// An input of one word may come again as the whole sentence: "Baustelle"
  /// ... "in 1500 Meter". Then the first input is taken back, once.
  Future<void> _takeBackFirstPart(String sentence) async {
    final first = _firstPart;
    _firstPart = null;
    if (first == null || _now().difference(first.at) > VoiceControl.numberWait) return;
    if (!sentence.trim().toLowerCase().startsWith(first.text) || _actions.inputs != first.inputs) return;
    if (!_actions.canUndo) return;
    await _actions.undo();
    _speechAt = first.spoken ?? _lastSigns?.at ?? _speechAt; // the first word was the beginning
    _lastSigns = null;
  }

  /// "Vorfahrt" ... "Vorfahrt achten": the same sign, now with its whole name.
  bool _completesSign(VoiceCommand command) {
    final last = _lastSigns;
    return last != null && command is ReportSigns && command.completes(ReportSigns(last.kinds));
  }

  /// "Stopp" ... "100 Meter": such a sign has no length, it is that far ahead.
  Future<bool> _lengthIsDistance(int meters) async {
    final last = _lastSigns, first = _firstPart;
    if (last == null || first == null || !last.kinds.every((k) => k.atOnePlace)) return false;
    await _takeBackFirstPart(first.text);
    if (_lastSigns != null) return false; // too late, or something else came
    await _advance(Advance(ReportSigns(last.kinds), meters));
    return true;
  }

  /// Notes the input just made, for [_takeBackFirstPart]; one that changed
  /// nothing since [before] inputs has nothing to take back.
  void _noteFirstPart(String sentence, int before) => _firstPart = _actions.inputs == before
      ? null
      : (text: sentence.trim().toLowerCase(), at: _now(), inputs: _actions.inputs, spoken: _spokenAt);

  String _nameOf(VoiceCommand what) => switch (what) {
    SetLimit(:final kmh, :final window) => LengthTexts.limitName(kmh, window?.label),
    LiftLimit() => LengthTexts.limitEnd,
    StartTown() => Texts.roadUrban,
    EndTown() => TownTexts.endSay,
    ReportSigns(:final kinds) => kinds.map((k) => k.label).join(', '),
    _ => GameTexts.sign,
  };

  /// "Tempo 60 rechts": waits for the exit, nothing changes on the road.
  void _exit(ExitLimit command) {
    unawaited(_game.score('exit ${command.kmh}', () => _actions.exitLimit(command.kmh, left: command.left)));
    _show(SignNames.exitBanner(command.kmh), stays: exitFor);
  }

  /// "Tempolimit löschen": a correction like "Baustelle löschen".
  void _removeRemembered(VoiceCommand command) {
    final before = _actions.inputs;
    final String text;
    if (command is RemoveTown) {
      text = switch (_actions.removeTown(end: command.end)) {
        null => TownTexts.removeNoneBanner,
        true => TownTexts.removedBanner,
        false => TownTexts.endRemovedBanner,
      };
    } else {
      final gone = _actions.removeLimit(command is RemoveLimit ? command.kmh : null);
      text = gone == null ? SignNames.limitNoneBanner : SignNames.limitRemovedBanner(gone);
    }
    _show(text);
    if (_actions.inputs != before) unawaited(_game.correction(before));
  }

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
      if (what.kinds.contains(SignKind.allEnd)) {
        _actions.planAhead(PlanKind.liftLimit, meters, spokenAt: spokenAt, heard: name, when: _now());
      }
      final game = _actions.game;
      await game.load();
      if (!game.on) return what.kinds.contains(SignKind.allEnd) ? _show(understood) : null;
      final at = _actions.routePointAhead(meters, spokenAt: spokenAt);
      if (at != null) {
        final added = await game.add(what.kinds, at.at, at.bearing);
        if (added.fresh.isEmpty) return _show(GameTexts.already);
        _actions.remember(() async => game.takeBack(added.fresh), moveBack: (_) => false);
        _cueOf(CueKind.sign, null, what.kinds.first);
        return _show(understood);
      }
      final plan = _actions.planAhead(
        PlanKind.signs,
        meters,
        signs: what.kinds,
        spokenAt: spokenAt,
        heard: '$name, ${AheadVoiceTexts.listDistance(dist)}',
        when: _now(),
      );
      return _show(plan == null ? GameTexts.noPosition : AheadVoiceTexts.pending(name));
    }
    final (kind, kmh, window) = switch (what) {
      SetLimit(:final kmh, :final window) => (PlanKind.limit, kmh, window),
      LiftLimit() => (PlanKind.liftLimit, null, null),
      StartTown() => (PlanKind.town, null, null),
      _ => (PlanKind.townEnd, null, null),
    };
    AheadPlan? plan;
    unawaited(
      _game.score(
        'ahead $name',
        () => plan = _actions.planAhead(
          kind,
          meters,
          kmh: kmh,
          window: window,
          spokenAt: spokenAt,
          heard: '$name, ${AheadVoiceTexts.listDistance(dist)}',
          when: _now(),
        ),
        spokenAt: spokenAt,
      ),
    );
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
    final lead =
        words.length > 1 &&
        const {'bitte', 'jetzt', 'hier', 'noch', 'also', 'ja', 'mal'}.contains(words.first.toLowerCase());
    if (words.length > 10 || !hasCommandWord(words[lead ? 1 : 0])) return;
    if (!hinted) _show(AheadVoiceTexts.notUnderstoodBanner(sentence.trim()), unclear: true);
    _actions.unclear(sentence.trim(), _now(), spokenAt: _spokenAt);
  }
}
