part of 'voice_control.dart';

/// Signs the camera has read: the same inputs as if the driver had said them, also
/// while the microphone is off.
extension VoiceControlCamera on VoiceControl {
  /// How long the banner stays, with its button to take the input back.
  static const seenFor = Duration(seconds: 8);

  /// The banner tells what the camera put in.
  bool get bannerSeen => _banner != null && _seenBack != null;

  /// The sign the banner asks about: it may only be for those who turn off. Else null.
  Seen? get bannerAsks => _banner == null ? null : _asked;

  /// What the plate below that sign says.
  SignPlate? get bannerPlate => bannerAsks == null ? null : _askedPlate;

  /// Asks about the sign [what] without putting it in. A sign that was put in goes first,
  /// but one that was only [glimpsed] stands behind that and is asked about at once.
  /// [no] is told of a "Nein".
  void askSeen(Seen what, {SignPlate? plate, SignShot? cut, bool glimpsed = false, void Function()? no}) {
    if (bannerSeen && !glimpsed) return;
    final name = seenName(what, plate), wet = plate?.kind == PlateKind.wet;
    _askedPlate = plate;
    _glimpsed = glimpsed;
    final text = glimpsed
        ? CameraTexts.glimpsed(name)
        : wet
        ? CameraTexts.wet(name)
        : CameraTexts.unsure(name);
    Future<void> enter() async {
      if (!await enterSeen(what, plate, cut, true)) _show(CameraTexts.stays(name));
    }

    Future<void> refuse() async {
      no?.call();
      _show(CameraTexts.refused);
    }

    _acceptAsked = enter;
    _refuseAsked = refuse;
    _show(
      text,
      stays: seenFor,
      asks: what,
      question: SeenQuestion(_now(), _actions.inputs, yes: enter, no: refuse, enters: true),
    );
  }

  /// The question is about a sign that was seen only shortly.
  bool get bannerGlimpsed => bannerAsks != null && _glimpsed;

  /// "Nein" in the banner: nothing goes in, nobody asks again.
  Future<void> refuseSeen() async {
    if (bannerAsks == null) return;
    _clearBanner();
    await _refuseAsked?.call();
  }

  /// "Ja" or "Nein", said by the driver. Only what the camera told or asked when they
  /// began to speak is answered; at any other time the word is just talk.
  Future<void> _answered(Answer answer) async {
    final asked = _questions.take(_now(), _speechAt);
    if (asked == null) return;
    // Once the message has gone, a newer input may hold: an older sign must neither
    // replace it nor bring back what held before.
    final changes = answer.yes == asked.enters, newer = asked.inputs != _actions.inputs;
    if (changes && asked.gone != null && (newer || answer.yes && asked.replaced)) return;
    final act = answer.yes ? asked.yes : asked.no;
    if (!asked.replaced || _banner == null) return act();
    _seeing = true; // what is told by now stays on the screen
    try {
      await act();
    } finally {
      _seeing = false;
    }
    _changed();
  }

  /// Tells what the camera changed and asks about later. A sign that was put in goes first.
  void tellSeen(String text) {
    if (!bannerSeen) _show(text, stays: seenFor);
  }

  /// A word on the camera itself. False while something else is told: it can wait.
  bool tellAim(String text) {
    if (_banner != null) return false;
    _aimTold = text;
    _show(text, stays: readFor);
    return true;
  }

  /// The banner tells of the camera itself, and no input was understood.
  bool get bannerAim => _banner != null && _banner == _aimTold;

  void _clearBanner() {
    _bannerTimer?.cancel();
    _banner = _seenBack = null;
    _questions.clear();
  }

  /// How long a sign is told that was only read.
  static const readFor = Duration(seconds: 4);

  /// The sign the banner tells of without having put it in, else null.
  Seen? get bannerRead => _banner == null ? null : _read;

  /// The same, if it holds already: the head-up view has no words to say that it does not.
  Seen? get bannerKnown => _readKnown ? bannerRead : null;

  /// Tells of [what], which the camera has read and which changes nothing. Only where
  /// nothing else is told.
  void tellRead(String text, Seen what, {required bool known}) {
    if (_banner != null && _read == null) return;
    _readKnown = known;
    _show(text, stays: readFor, reads: what);
  }

  /// "Ja" in the banner: the sign holds.
  Future<void> acceptSeen() async {
    if (bannerAsks == null) return;
    _clearBanner();
    _changed();
    await _acceptAsked?.call();
  }

  /// Puts in what stands on the sign [what] at the car. False if it is there already.
  /// [agreed]: the driver has said so.
  Future<bool> enterSeen(Seen what, [SignPlate? plate, SignShot? cut, bool agreed = false]) async {
    final before = _actions.inputs, game = _actions.game;
    final inputs = _actions.car.tripInputs, had = {for (final e in inputs.entries) e.id};
    final spoke = _speechAt, said = _lastSigns;
    final wasThere = _cue;
    await game.load();
    _speechAt = _lastSigns = null; // the sign stands here, not where the driver last spoke
    _seeing = true;
    game.scores = false;
    Future<void> Function()? back;
    try {
      final works = commandsFor(what, plate: plate, inRoadworks: _actions.car.reports.openRoadworks != null);
      for (final c in works) {
        final end = c is EndRoadworks ? _worksBack() : null;
        await _actions.car.tripInputs.heardFrom(CameraTexts.heard, () => _run(c), picture: cut);
        if (end != null) _actions.remember(end);
      }
      final ahead = beginsIn(what, plate), here = _actions.here(null);
      if (ahead != null && here != null) game.begins(kindOf(what.sign!)!, here.at, here.bearing, ahead);
      final undo = _actions.undoSince(before);
      final made = {for (final e in inputs.entries) e.id}.difference(had);
      back = undo == null
          ? null
          : () async {
              await undo();
              inputs.dropPictures((e) => made.contains(e.id));
            };
    } finally {
      _speechAt = spoke;
      _lastSigns = said;
      _seeing = false;
      game.scores = true;
    }
    if (back == null) return false;
    // A sign that is saved already brings no new picture.
    if (identical(_cue, wasThere)) _cue = VoiceCue(++_cueCount, CueKind.liftLimit, null, null, true);
    final name = seenName(what, plate), takeBack = back;
    Future<void> reject() async {
      if (!_seeing) _clearBanner();
      _cue = null;
      _changed();
      await takeBack();
      _show(CameraTexts.takenBack(name));
    }

    _show(
      agreed ? CameraTexts.agreed(name) : CameraTexts.entered(name),
      stays: agreed ? VoiceControl.bannerFor : seenFor,
      back: reject,
      question: SeenQuestion(
        _now(),
        _actions.inputs,
        yes: () async => _show(CameraTexts.stays(name)),
        no: reject,
        enters: false,
      ),
    );
    return true;
  }

  /// "Falsch" in the banner: what the camera has just put in goes, and what held before
  /// comes back.
  Future<void> rejectSeen() async => _seenBack?.call();

  /// The roadworks as they are now, with their limit.
  Future<void> Function() _worksBack() {
    final c = _actions.car, open = c.reports.openRoadworks!, sign = c.limits.own.sign;
    return () async {
      c.reports.revert(open);
      if (sign != null && c.limits.own.sign != sign) c.limits.tapSign(sign);
    };
  }
}
