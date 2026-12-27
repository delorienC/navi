part of 'voice_control.dart';

/// What the signs by voice do: roadworks ahead and the notice for a replaced limit.
extension VoiceControlSigns on VoiceControl {
  void _worksAhead(int meters, bool tooFar, [int? kmh]) {
    if (tooFar) return _show(AheadVoiceTexts.roadworksAheadTooFar);
    final spokenAt = _spokenAt;
    AheadResult? result; // the input runs at once, the point of the game follows
    unawaited(
      _game.score(
        'works ahead',
        () => result = _actions.roadworksAhead(
          meters,
          spokenAt: spokenAt,
          kmh: kmh,
          heard: '${Texts.roadworks} $kmh, ${AheadVoiceTexts.listDistance(AheadVoiceTexts.shortDistance(meters))}',
          when: _now(),
        ),
        spokenAt: spokenAt,
      ),
    );
    switch (result ?? AheadResult.none) {
      case AheadResult.marked:
        _cueOf(CueKind.roadworks);
        _show(
          kmh == null
              ? AheadVoiceTexts.roadworksAheadBanner(meters)
              : AheadVoiceTexts.banner('${Texts.roadworks} $kmh', AheadVoiceTexts.shortDistance(meters)),
        );
      case AheadResult.noted:
        _cueOf(CueKind.roadworks);
        _show(AheadVoiceTexts.roadworksAheadNoRouteBanner(meters));
      case AheadResult.none:
        break;
    }
  }

  /// The driver set a limit and drove on: old remembered values on the stretch
  /// driven were removed. The notice comes only when something was removed.
  void replacedNotice(int kmh) => !_on ? null : _show(AheadVoiceTexts.limitChangedBanner(kmh));
}
