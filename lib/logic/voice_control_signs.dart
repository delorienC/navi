part of 'voice_control.dart';

/// What the signs by voice do: roadworks ahead and the notice for a replaced limit.
extension VoiceControlSigns on VoiceControl {
  void _worksAhead(int meters, bool tooFar) {
    if (tooFar) return _announce(AheadVoiceTexts.roadworksAheadTooFarSpoken, AheadVoiceTexts.roadworksAheadTooFar);
    final spokenAt = _speechAt != null && _now().difference(_speechAt!) < VoiceControl.numberWait ? _speechAt : null;
    AheadResult? result; // the input runs at once, the point of the game follows
    unawaited(_game.score('works ahead', () => result = _actions.roadworksAhead(meters, spokenAt: spokenAt),
        spokenAt: spokenAt));
    switch (result ?? AheadResult.none) {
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
}
