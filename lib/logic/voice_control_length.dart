part of 'voice_control.dart';

/// Signs and limits that hold only so far: with the length in the sentence or
/// said alone right after.
extension VoiceControlLength on VoiceControl {
  Future<void> _lasting(Lasting command) async {
    final sign = command.sign, meters = command.fits ? command.meters : null;
    if (sign == null) {
      if (await _lengthIsDistance(command.meters)) return;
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

  void _badLength() => _show(LengthTexts.badBanner);

  Future<void> _signsInput(ReportSigns command, {int? meters, DateTime? spokenAt, int? length}) async {
    var at = spokenAt ?? _spokenAt;
    // "Ampel" ... "Ampel Vorfahrtsstraße": the first is saved already, the
    // rest stands beside it although the car has driven on.
    final last = _lastSigns, now = _now();
    var kinds = command.kinds;
    if (last != null && meters == null && now.difference(last.said) <= VoiceControl.numberWait) {
      final rest = [
        for (final k in kinds)
          if (!last.kinds.contains(k)) k,
      ];
      if (rest.isNotEmpty && rest.length + last.kinds.length == kinds.length) {
        command = ReportSigns(rest);
        at = last.at ?? at;
      }
    }
    _lastSigns = meters == null ? (kinds: kinds, at: at, said: now) : null;
    if (command.kinds.contains(SignKind.allEnd)) {
      _actions.setLimit(liftSign);
      if (!_actions.game.on) _confirm(SignNames.allEnd);
    }
    final set = await _game.report(command, meters: meters, spokenAt: at, length: length);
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
        _show(LengthTexts.banner(LengthTexts.limitName(kmh), m));
        return true;
      },
    );
  }

  void _limitInput(int kmh, TimeWindow? window, {int? length}) {
    final inForce = _actions.inForce(kmh, window);
    unawaited(
      _game.score('limit $kmh', () {
        _actions.setLimit(kmh, window: window);
        if (length != null) _actions.limitLength(length, inForce: inForce);
      }),
    );
    _awaitMore(kmh, window);
    _cueOf(CueKind.limit, kmh);
    final off = window != null && !window.contains(_now());
    if (length != null) {
      _show(LengthTexts.banner(LengthTexts.limitName(kmh, window?.label), length));
    } else if (window == null) {
      _confirm('${Texts.actionSpeedLimit} $kmh');
    } else {
      _show(off ? TimedTexts.nowOffBanner(kmh, window) : TimedTexts.banner(kmh, window));
    }
  }
}
