part of 'voice_control.dart';

/// Inputs that take more than a line: the hours of a limit and a sign that
/// stood some metres back.
extension VoiceControlInputs on VoiceControl {
  /// True while a Bluetooth headset is the microphone.
  ValueListenable<bool> get headset => _listener.headset;

  /// Hear through a connected Bluetooth headset or hands-free kit?
  set headsetAllowed(bool on) => _listener.headsetAllowed = on;

  /// "Tempo 70, Schild Überholverbot": one after the other, shown together.
  Future<void> _runSeveral(List<VoiceCommand> commands, String sentence) async {
    _stopWait();
    if (_repeated('$commands', sentence)) return;
    _joining = true;
    _joined = null;
    try {
      for (final c in commands) {
        await _actions.heardFrom(sentence, () => _run(c));
      }
    } finally {
      _joining = false;
    }
  }

  /// The hours for the limit just set; nothing happens without one.
  int? _addHours(TimeWindow window) {
    if (!_hoursOpen) return null;
    _hoursOpen = false;
    return _actions.addHours(window);
  }

  void _hoursOnly(TimeWindow window) {
    final kmh = _addHours(window);
    if (kmh == null) return;
    _show(window.contains(_now()) ? TimedTexts.banner(kmh, window) : TimedTexts.nowOffBanner(kmh, window));
  }

  /// When the sentence began, null if that is too long ago to belong to it.
  DateTime? get _spokenAt {
    final began = _speechAt;
    return began != null && _now().difference(began) < VoiceControl.numberWait ? began : null;
  }

  /// The sign stood [meters] before the place where the driver began to speak.
  Future<void> _setBack(VoiceCommand? sign, int meters) async {
    final spokenAt = _spokenAt;
    final lasting = sign is Lasting ? sign : null;
    if (lasting != null) sign = lasting.sign;
    final length = lasting != null && lasting.fits ? lasting.meters : null;
    if (lasting != null && !lasting.fits) _badLength();
    if (sign is ReportSigns) return _signsInput(sign, meters: meters, spokenAt: spokenAt, length: length);
    void place(String key, void Function() set) => unawaited(
      _game.score(
        key,
        () => _actions.placedBack(meters, set, spokenAt: spokenAt),
        meters: meters,
        spokenAt: spokenAt,
      ),
    );
    // Signs of the game move and confirm themselves.
    if (sign == null && _actions.movesSigns) {
      _actions.moveBack(meters);
      return;
    }
    // Where the entry will lie; null if the way back is not known.
    final at = sign == null || sign is AddHours ? null : _actions.wayBack(meters, spokenAt: spokenAt);
    final shown = switch (sign) {
      SetLimit(:final kmh, :final window) =>
        '${LengthTexts.limitName(kmh, window?.label)}${length == null ? '' : ', ${LengthTexts.shown(length)}'}',
      LiftLimit() => LengthTexts.limitEnd,
      AddHours() => TimedTexts.name,
      StartTown() => Texts.roadUrban,
      EndTown() => TownTexts.endSay,
      _ => GameTexts.sign,
    };
    switch (sign) {
      case SetLimit(:final kmh, :final window):
        final inForce = _actions.inForce(kmh, window);
        place('limit $kmh', () {
          _actions.setLimit(kmh, window: window);
          if (length != null) _actions.limitLength(length, inForce: inForce, back: meters);
        });
        _awaitMore(kmh, window);
        _cueOf(CueKind.limit, kmh);
      case LiftLimit():
        place('limit end', () => _actions.setLimit(liftSign));
        _cueOf(CueKind.liftLimit);
      case StartTown():
        place('town', _actions.startTown);
        _cueOf(CueKind.town);
      case EndTown():
        place('town end', _actions.endTown);
        _cueOf(CueKind.townEnd);
      case AddHours(:final window):
        if (_addHours(window) == null || !_actions.moveBack(meters)) return;
      default:
        if (!_actions.moveBack(meters)) return;
    }
    final kmh = sign is SetLimit ? sign.kmh : _actions.limitKmh;
    final where = at ?? (sign == null || sign is AddHours ? _actions.limitStart : null);
    if (where != null) {
      final name = switch (sign) {
        SetLimit(:final kmh) => LengthTexts.limitName(kmh),
        LiftLimit() => LengthTexts.limitEnd,
        StartTown() => Texts.roadUrban,
        EndTown() => TownTexts.endSay,
        _ => kmh == null ? Texts.actionSpeedLimit : LengthTexts.limitName(kmh),
      };
      _placed.put(name, where, meters, kmh: sign is SetLimit || sign == null || sign is AddHours ? kmh : null);
    }
    _show(MicTexts.heardBack(shown, meters));
  }

  /// "Keine Baustelle": the roadworks noted here go.
  void _worksGone() {
    final before = _actions.inputs;
    if (!_actions.roadworksGone()) return _show(AheadVoiceTexts.roadworksNoneBanner);
    _show(AheadVoiceTexts.roadworksGoneBanner);
    unawaited(_game.correction(before));
  }
}
