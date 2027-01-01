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

  /// Tells of the sign [what] without putting it in. A sign that was put in goes first.
  /// With [no] it was seen too shortly to be sure: "Nein" is an answer, too.
  void askSeen(Seen what, {SignPlate? plate, Uint8List? cut, void Function()? no}) {
    if (bannerSeen) return;
    final name = seenName(what, plate), wet = plate?.kind == PlateKind.wet;
    _askedPlate = plate;
    _askedCut = cut;
    _askedNo = no;
    final text = no != null
        ? CameraTexts.glimpsed(name)
        : wet
        ? CameraTexts.wet(name)
        : CameraTexts.unsure(name);
    _show(text, stays: seenFor, asks: what);
  }

  /// The question is about a sign that was seen only shortly.
  bool get bannerGlimpsed => bannerAsks != null && _askedNo != null;

  /// "Nein" in the banner: there was no such sign, nobody asks again.
  void refuseSeen() {
    _askedNo?.call();
    _clearBanner();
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

  /// "Gilt" in the banner: the sign holds.
  Future<void> acceptSeen() async {
    final what = bannerAsks, plate = bannerPlate;
    if (what == null) return;
    _clearBanner();
    _changed();
    await enterSeen(what, plate, _askedCut);
  }

  /// Puts in what stands on the sign [what] at the car. False if it is there already.
  Future<bool> enterSeen(Seen what, [SignPlate? plate, Uint8List? cut]) async {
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
      // "Vorfahrt" counts until the junction; where none is known, as far as it may be.
      if (what.sign == SeenSign.priority && here != null && _actions.junctionFor(SignKind.priority, here.at) == null) {
        game.showFor(SignKind.priority, here.at, here.bearing, _actions.car.limits.inTown ? 50 : 250);
      }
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
    _show(CameraTexts.entered(seenName(what, plate)), stays: seenFor, back: back);
    return true;
  }

  /// "Weg" in the banner: what the camera has just put in goes, and what held before
  /// comes back.
  Future<void> rejectSeen() async {
    final back = _seenBack;
    if (back == null) return;
    _clearBanner();
    _cue = null;
    _changed();
    await back();
    _changed();
  }

  /// The roadworks as they are now, with their limit.
  Future<void> Function() _worksBack() {
    final c = _actions.car, open = c.reports.openRoadworks!, sign = c.limits.own.sign;
    return () async {
      c.reports.revert(open);
      if (sign != null && c.limits.own.sign != sign) c.limits.tapSign(sign);
    };
  }
}
