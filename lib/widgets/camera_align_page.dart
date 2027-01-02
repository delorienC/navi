import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../logic/camera_sight.dart';
import '../logic/camera_watch.dart';
import '../services/sign_reader/sign_arch.dart';
import '../texts_camera.dart';
import 'app_theme.dart';
import 'camera_badges.dart';
import 'camera_picture.dart';

/// Shows what Navi looks at, with a frame around each sign, and lets the driver
/// choose what is sharp, with a tap. The phone finds by itself where the road ends; the
/// driver may pull the arch there, too. Only while the car stands: as soon as it rolls
/// the page closes.
class CameraAlignPage extends StatefulWidget {
  const CameraAlignPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const CameraAlignPage()));

  @override
  State<CameraAlignPage> createState() => _CameraAlignPageState();
}

class _CameraAlignPageState extends State<CameraAlignPage> {
  final _watch = CameraWatch.instance;
  ui.Image? _image;
  int _turns = 0;
  bool _drawing = false, _closed = false, _away = false;
  late final AppLifecycleListener _lifecycle;

  /// Where the driver tapped, until the camera is sharp and a moment longer.
  Offset? _focus;
  bool _failed = false;

  /// The edge the handle was pulled too close to.
  RoadOff? _off;
  bool _pulling = false;
  int _taps = 0;
  Timer? _focusGone;

  @override
  void initState() {
    super.initState();
    // The phone keeps a small picture of the screen when the app is left: none
    // of the camera shall be in it.
    _lifecycle = AppLifecycleListener(onInactive: () => _leave(true), onResume: () => _leave(false));
    _watch.addListener(_onWatch);
    _watch.preview.addListener(_onFrame);
    // Not while the page is being built: others listen, too.
    scheduleMicrotask(() {
      if (mounted) _watch.align(true);
    });
  }

  @override
  void dispose() {
    _watch.removeListener(_onWatch);
    _watch.preview.removeListener(_onFrame);
    if (_pulling) _watch.keepAim(); // the car rolls
    scheduleMicrotask(() => _watch.align(false));
    _lifecycle.dispose();
    _focusGone?.cancel();
    _image?.dispose();
    super.dispose();
  }

  void _leave(bool away) => setState(() {
    _away = away;
    if (!away) return;
    _image?.dispose();
    _image = null;
  });

  void _onWatch() {
    if (!mounted || _closed) return;
    if (_watch.standing) return setState(() {});
    _closed = true;
    final route = ModalRoute.of(context);
    if (route != null) Navigator.of(context).removeRoute(route);
  }

  Future<void> _onFrame() async {
    final frame = _watch.preview.value;
    if (frame == null || _drawing || _away) return;
    _drawing = true;
    final image = await colourPicture(frame);
    _drawing = false;
    if (!mounted || _away) return image.dispose();
    setState(() {
      _image?.dispose();
      _image = image;
      if (_turns != frame.rotation ~/ 90) _off = null; // the phone was turned
      _turns = frame.rotation ~/ 90;
    });
  }

  void _pull(Offset at) {
    // The phone was turned just now: the picture still lies as before.
    if (_watch.preview.value?.rotation != _turns * 90) return;
    setState(() {
      _pulling = true;
      _off = _watch.aimAt(at);
    });
  }

  void _letGo() {
    _watch.keepAim();
    if (mounted) setState(() => _pulling = false);
  }

  Future<void> _sharpen(Offset at) async {
    final mine = ++_taps;
    _focusGone?.cancel();
    setState(() {
      _focus = at;
      _failed = false;
    });
    final sharp = await _watch.focusAt(at);
    if (!mounted || mine != _taps) return;
    setState(() => _failed = !sharp);
    _focusGone = Timer(const Duration(seconds: 1), () => setState(() => _focus = null));
  }

  void _bySelf() {
    _taps++;
    setState(() {
      _focus = _off = null;
      _failed = false;
    });
    _watch.aimBySelf();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(CameraTexts.align)),
    body: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: LayoutBuilder(
          builder: (context, room) => room.maxWidth > room.maxHeight
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _view()),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 260,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [_hint(), const SizedBox(height: 12), ..._status()],
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _hint(),
                    const SizedBox(height: 12),
                    Expanded(child: _view()),
                    const SizedBox(height: 12),
                    ..._status(),
                  ],
                ),
        ),
      ),
    ),
  );

  static const _calm = {AimState.aligned, AimState.height, AimState.byHand};

  /// How the arch is aligned, that the road ends too close to an edge, or why the camera sees poorly.
  /// As high as the longest of them, so that the picture does not jump.
  Widget _hint() {
    final off = _off ?? _watch.aimOff, poor = _watch.poor, state = _watch.aimState;
    final now = off != null ? _offText(off) : (poor != null ? _reason(poor) : _stateText(state));
    final calm = off == null && poor == null && _calm.contains(state);
    final texts = {
      ...AimState.values.map(_stateText),
      ...RoadOff.values.map(_offText),
      ...PoorSight.values.map(_reason),
    }.toList();
    return Semantics(
      liveRegion: !calm || state == AimState.aligned,
      child: IndexedStack(
        index: texts.indexOf(now),
        children: [
          for (final text in texts)
            Text(text, style: TextStyle(fontSize: 16, fontWeight: calm ? null : FontWeight.w600)),
        ],
      ),
    );
  }

  static String _stateText(AimState state) => switch (state) {
    AimState.byHand => CameraTexts.aimByHand,
    AimState.aligned => CameraTexts.aimDone,
    AimState.height => CameraTexts.aimHeight,
    AimState.edge || AimState.failed => CameraTexts.aimFailed,
    AimState.flat => CameraTexts.aimFlat,
    AimState.blind => CameraTexts.aimBlind,
  };

  static String _offText(RoadOff off) => switch (off) {
    RoadOff.left => CameraTexts.offLeft,
    RoadOff.right => CameraTexts.offRight,
    RoadOff.above || RoadOff.below => CameraTexts.offHigh,
  };

  static String _reason(PoorSight poor) => switch (poor) {
    PoorSight.dark => CameraTexts.poorDark,
    PoorSight.blurred => CameraTexts.poorBlurred,
    PoorSight.slow => CameraTexts.poorSlow,
  };

  Widget _view() {
    final image = _image, trouble = _watch.trouble, note = _watch.note;
    return Stack(
      alignment: Alignment.center,
      children: [
        if (trouble != null || image == null)
          Text(
            trouble == null ? CameraTexts.waiting : cameraTroubleText(trouble),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: context.softTextColor),
          )
        else
          ValueListenableBuilder(
            valueListenable: _watch.marks,
            builder: (context, marks, _) => CameraPicture(
              image: image,
              turns: _turns,
              marks: marks,
              end: _watch.roadEnd,
              focus: _focus,
              onTap: _sharpen,
              onPull: _pull,
              onLetGo: _letGo,
              pulling: _pulling,
            ),
          ),
        if (note != null && !_pulling) Positioned(top: 12, child: IgnorePointer(child: SeenCard(note))),
      ],
    );
  }

  /// What is sharp now, and the way back. The button keeps its room, so that the
  /// picture does not jump when it comes.
  List<Widget> _status() {
    final chosen = _watch.focusChosen;
    return [
      Semantics(
        liveRegion: true,
        // As high as the longest of them, for the same reason.
        child: IndexedStack(
          alignment: Alignment.center,
          index: _failed ? 0 : (chosen ? 1 : 2),
          children: [
            for (final text in const [CameraTexts.notSharp, CameraTexts.sharp, CameraTexts.focusFree])
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Visibility(
        visible: _watch.aimChosen,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: _bySelf,
          child: const Text(CameraTexts.aimBySelf),
        ),
      ),
    ];
  }
}
