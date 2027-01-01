part of 'camera_watch.dart';

/// Aligning the camera: what the driver sees of it, and what they choose.
extension CameraWatchAlign on CameraWatch {
  /// Where the road ends with the phone held as it is, see SignArch.
  Offset get roadEnd => _aim.endAt(_rotation, _pose.level.up) ?? _ownEnd?.end ?? Offset.zero;

  /// What the phone found by itself, and the edge it is too close to.
  ({Offset end, RoadOff? off})? get _ownEnd {
    final own = _pose.level.endAt(_rotation);
    return own == null || _high == 0 ? null : SignArch.within(own, _wide, _high);
  }

  /// How well it is known.
  AimState get aimState {
    if (_aim.endAt(_rotation, _pose.level.up) != null) return AimState.byHand;
    final own = _pose.state(_rotation);
    return const {AimState.aligned, AimState.height}.contains(own) && _ownEnd?.off != null ? AimState.edge : own;
  }

  /// The edge that what the phone found is too close to.
  RoadOff? get aimOff => aimState == AimState.edge ? _ownEnd?.off : null;

  /// The size of an upright picture that is [width] x [height] before it is turned.
  void _sized(int width, int height, int rotation) {
    _rotation = rotation;
    final lies = rotation % 180 != 0;
    _wide = (lies ? height : width).toDouble();
    _high = (lies ? width : height).toDouble();
  }

  /// Once on each drive a word whether the arch fits; trouble only if it stays.
  void _tellAim(NaviController c) {
    final state = aimState, now = _now();
    if (state != _aimWas) {
      _aimWas = state;
      _aimSince = now;
      _log?.add('camera_aim', {
        'state': state.name,
        'x': _rounded(roadEnd.dx),
        'y': _rounded(roadEnd.dy),
        ..._pose.level.toJson(),
      });
    }
    if (_aimTold || !_driving || standing || c.headUp) return;
    final trouble = !const {AimState.byHand, AimState.aligned, AimState.height}.contains(state);
    if (!trouble && state != AimState.aligned) return;
    if (trouble && now.difference(_aimSince ?? now) < CameraWatch.troubleFor) return;
    _aimTold = c.mic.tellAim(trouble ? CameraTexts.aimLater : CameraTexts.aimed);
  }

  static double _rounded(double v) => double.parse(v.toStringAsFixed(3));

  /// Pictures for the page on which the camera is aligned.
  void align(bool on) {
    if (on == _aligning) return;
    _aligning = on;
    if (on) trouble = null;
    preview.value = null;
    marks.value = const [];
    _forget();
    _feed();
  }

  /// Whether the driver chose what is sharp, and that or where the road ends.
  bool get focusChosen => _aim.focus != null;
  bool get aimChosen => focusChosen || aimState == AimState.byHand;

  /// The road ends at [at], in shares of the upright preview. Gives the edge it is
  /// too close to.
  RoadOff? aimAt(Offset at) {
    final p = preview.value;
    if (p == null) return null;
    final lies = p.rotation % 180 != 0, width = lies ? p.height : p.width, height = lies ? p.width : p.height;
    final off = _aim.setEnd(p.rotation, at, width.toDouble(), height.toDouble(), _pose.level.up);
    _sightings.clear(); // those in view may lie on the road now
    _changed();
    return off;
  }

  /// Keeps where the road ends for all drives with the phone held like this.
  void keepAim() => unawaited(_aim.keepEnds());

  /// Makes the place [at] of the upright preview sharp, for all drives. False if it did not
  /// get sharp; then it is the distance.
  Future<bool> focusAt(Offset at) async {
    final spot = SignArch.lying(at, _rotation ~/ 90);
    final mine = ++_choices;
    _focusing = true;
    final distance = await _camera.focusAt(spot.dx.clamp(0, 1), spot.dy.clamp(0, 1));
    if (mine != _choices) return true; // another choice was made meanwhile
    _focusing = false;
    if (!_aligning) return true; // the page is closed: what was kept stays
    await _keepFocus(distance);
    return distance != null;
  }

  /// Sharp in the distance again, and the phone finds the end of the road by itself.
  Future<void> aimBySelf() {
    _choices++;
    _focusing = false;
    _aim.setEnd(_rotation, null, 1, 1, null);
    keepAim();
    _sightings.clear();
    return _keepFocus(null);
  }

  Future<void> _keepFocus(double? distance) async {
    final kept = _aim.setFocus(distance);
    _tuning.start(distance);
    await _tune(_tuning.settings);
    await kept;
    _changed();
  }
}
