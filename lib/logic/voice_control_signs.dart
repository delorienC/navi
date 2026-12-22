part of 'voice_control.dart';

/// What the signs by voice do: roadworks ahead, hours, a sign set back.
extension VoiceControlSigns on VoiceControl {
  void _worksAhead(int meters, bool tooFar) {
    if (tooFar) return _announce(AheadVoiceTexts.roadworksAheadTooFarSpoken, AheadVoiceTexts.roadworksAheadTooFar);
    final spokenAt = _speechAt != null && _now().difference(_speechAt!) < VoiceControl.numberWait ? _speechAt : null;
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

  /// The hours for the limit just set; nothing happens without one.
  int? _addHours(TimeWindow window) {
    if (!_hoursOpen) return null;
    _hoursOpen = false;
    return _actions.addHours(window);
  }

  void _hoursOnly(TimeWindow window) {
    final kmh = _addHours(window);
    if (kmh == null) return;
    if (window.contains(_now())) {
      _announce(TimedTexts.spoken(kmh, window), TimedTexts.banner(kmh, window));
    } else {
      _announce(TimedTexts.nowOffSpoken(kmh), TimedTexts.nowOffBanner(kmh, window));
    }
  }

  /// The sign stood [meters] before the place where the driver began to speak.
  void _setBack(VoiceCommand? sign, int meters) {
    final began = _speechAt;
    final spokenAt = began != null && _now().difference(began) < VoiceControl.numberWait ? began : null;
    void place(void Function() set) => _actions.placedBack(meters, set, spokenAt: spokenAt);
    final (String spoken, String shown) = switch (sign) {
      SetLimit(:final kmh, :final window) =>
        ('$kmh gespeichert', window == null ? 'Tempo $kmh' : 'Tempo $kmh, ${window.label} Uhr'),
      LiftLimit() => ('Ende gespeichert', 'Tempolimit Ende'),
      AddHours() => ('Gespeichert', 'Uhrzeit'),
      StartTown() => ('50 gilt', 'Ortschaft'),
      EndTown() => ('Ende gespeichert', 'Ortschaft Ende'),
      _ => ('Gespeichert', 'Schild'),
    };
    switch (sign) {
      case SetLimit(:final kmh, :final window):
        place(() => _actions.setLimit(kmh, window: window));
        _limitAt = window == null ? _now() : null;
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
      case AddHours(:final window):
        if (_addHours(window) == null || !_actions.moveBack(meters)) return;
      default:
        if (!_actions.moveBack(meters)) return;
    }
    _say(MicTexts.savedBack(spoken, meters));
    _show(MicTexts.heardBack(shown, meters));
  }
}
