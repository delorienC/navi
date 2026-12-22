part of 'voice_control.dart';

/// Signs and limits that hold only so far: with the length in the sentence or
/// said alone right after.
extension VoiceControlLength on VoiceControl {
  Future<void> _lasting(Lasting command) async {
    final sign = command.sign, meters = command.fits ? command.meters : null;
    if (sign == null) {
      final target = _lengthTarget;
      if (target == null || _now().difference(target.at) > VoiceControl.hoursWait) return;
      _limitAt = target.limit ? _now() : null;
      _lengthTarget = target;
      if (meters == null) return _badLength();
      target.set(meters);
      return;
    }
    if (sign is SetLimit) {
      _limitInput(sign.kmh, sign.window, length: meters);
    } else if (sign is ReportSigns) {
      await _signsInput(sign, length: meters);
    }
    if (meters == null) _badLength();
  }

  void _badLength() => _announce(LengthTexts.badSpoken, LengthTexts.badBanner);

  Future<void> _signsInput(ReportSigns command, {int? meters, DateTime? spokenAt, int? length}) async {
    final set = await _game.report(command, meters: meters, spokenAt: spokenAt ?? _spokenAt, length: length);
    if (set != null) _lengthTarget = (at: _now(), limit: false, set: set);
  }

  /// A limit was said: the hours or the length may follow.
  void _awaitMore(int kmh, TimeWindow? window) {
    _limitAt = window == null ? _now() : null;
    _lengthTarget = (
      at: _now(),
      limit: true,
      set: (m) {
        _actions.limitLength(m, inForce: false);
        _announce(LengthTexts.limitSaid(kmh, m), LengthTexts.banner(LengthTexts.limitName(kmh), m));
        return true;
      },
    );
  }

  void _limitInput(int kmh, TimeWindow? window, {int? length}) {
    final inForce = _actions.inForce(kmh, window);
    unawaited(_game.score('limit $kmh', () {
      _actions.setLimit(kmh, window: window);
      if (length != null) _actions.limitLength(length, inForce: inForce);
    }));
    _awaitMore(kmh, window);
    _cueOf(CueKind.limit, kmh);
    final off = window != null && !window.contains(_now());
    if (length != null) {
      _announce(LengthTexts.limitSaid(kmh, length, window),
          LengthTexts.banner(LengthTexts.limitName(kmh, window?.label), length));
    } else if (window == null) {
      _confirm('Tempolimit $kmh');
    } else if (off) {
      _announce(TimedTexts.nowOffSpoken(kmh), TimedTexts.nowOffBanner(kmh, window));
    } else {
      _announce(TimedTexts.spoken(kmh, window), TimedTexts.banner(kmh, window));
    }
  }
}
