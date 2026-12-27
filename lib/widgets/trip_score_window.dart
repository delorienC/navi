import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/game/sign_game.dart';
import '../logic/navi_controller.dart';
import '../texts_game.dart';

/// What the window needs to know about the car; [speed] in m/s.
typedef DriveState = ({bool navigating, bool free, double speed});

/// Opens the window with the points when a trip with points has ended. While
/// the car still rolls it waits until the car stands, [keptFor] at most. The
/// window goes by itself after [shownFor], and at once when the car drives off
/// or a new drive starts: it must never cover a drive. A child of the map's
/// stack that takes no room in it.
class TripScoreWindow extends StatefulWidget {
  final SignGame game;

  /// Told when [state] may have changed.
  final Listenable drive;
  final DriveState Function() state;

  static const shownFor = Duration(seconds: 20);

  /// Faster than this (m/s, 10 km/h) the car drives: the window goes.
  static const movingFrom = 10 / 3.6;

  /// Slower than this (m/s, 3 km/h) for [standingFor] the car stands.
  static const standingBelow = 3 / 3.6;
  static const standingFor = Duration(seconds: 5);
  static const keptFor = Duration(minutes: 10);

  const TripScoreWindow({super.key, required this.game, required this.drive, required this.state, this.blocked});

  /// True while the inputs are checked first: the points wait.
  final bool Function()? blocked;

  TripScoreWindow.of(NaviController c, {super.key})
    : game = c.game,
      drive = c,
      state = (() => (navigating: c.navigating, free: c.free.active, speed: c.speed)),
      blocked = (() => c.tripInputs.asking);

  @override
  State<TripScoreWindow> createState() => _TripScoreWindowState();
}

class _TripScoreWindowState extends State<TripScoreWindow> {
  bool _waiting = false; // the window is about to open
  Route<void>? _route;
  Timer? _timer; // closes the window
  Timer? _standing, _expiry; // while the points wait for the car to stand
  bool _held = false;
  DriveState _before = (navigating: false, free: false, speed: 0);

  @override
  void initState() {
    super.initState();
    widget.game.addListener(_check);
    widget.drive.addListener(_onDrive);
    _check();
  }

  @override
  void dispose() {
    widget.game.removeListener(_check);
    widget.drive.removeListener(_onDrive);
    _stopTimers();
    super.dispose();
  }

  void _stopTimers() {
    _held = false;
    _timer?.cancel();
    _standing?.cancel();
    _expiry?.cancel();
    _standing = null;
  }

  void _check() {
    if (widget.game.tripScore == null) return _close();
    if (_waiting || _held || _route != null) return;
    if (widget.blocked?.call() ?? false) {
      _before = widget.state();
      return;
    }
    _waiting = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _ended())
      ..ensureVisualUpdate();
  }

  void _ended() {
    _waiting = false;
    if (!mounted || widget.game.tripScore == null) return;
    _before = widget.state();
    if (_before.speed < TripScoreWindow.standingBelow) return _open();
    _held = true;
    _expiry = Timer(TripScoreWindow.keptFor, widget.game.dismissTripScore);
  }

  void _onDrive() {
    if (_route == null && !_held) {
      if (widget.game.tripScore == null) return;
      if (!(widget.blocked?.call() ?? false)) return _check();
      final now = widget.state();
      final started = (now.navigating && !_before.navigating) || (now.free && !_before.free);
      _before = now;
      if (started) widget.game.dismissTripScore();
      return;
    }
    final now = widget.state();
    final started = (now.navigating && !_before.navigating) || (now.free && !_before.free);
    _before = now;
    if (started || (_route != null && now.speed > TripScoreWindow.movingFrom)) {
      return widget.game.dismissTripScore();
    }
    if (!_held) return;
    if (now.speed < TripScoreWindow.standingBelow) {
      _standing ??= Timer(TripScoreWindow.standingFor, _open);
    } else {
      _standing?.cancel();
      _standing = null;
    }
  }

  void _open() {
    final score = widget.game.tripScore;
    if (!mounted || score == null) return;
    _stopTimers();
    final route = _route = DialogRoute<void>(context: context, builder: (context) => _dialog(context, score));
    _timer = Timer(TripScoreWindow.shownFor, widget.game.dismissTripScore);
    Navigator.of(context, rootNavigator: true).push(route).then((_) {
      // Closed by the button, the barrier or "back".
      if (_route != route) return;
      _route = null;
      _timer?.cancel();
      if (mounted) widget.game.dismissTripScore();
    });
  }

  void _close() {
    _stopTimers();
    final route = _route;
    if (route == null) return;
    _route = null;
    if (mounted && route.isActive) Navigator.of(context, rootNavigator: true).removeRoute(route);
  }

  Widget _dialog(BuildContext context, TripScore score) {
    final detail = GameTexts.tripDetail(score.signs, score.corrections);
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.emoji_events, size: 40),
      title: Semantics(
        label: GameTexts.endSpoken(score.today),
        excludeSemantics: true,
        child: Column(
          children: [
            const Text(GameTexts.today, style: TextStyle(fontSize: 16)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                GameTexts.points(score.today),
                style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
      content: detail == null
          ? null
          : Text(
              detail,
              semanticsLabel: GameTexts.tripDetailRead(score.signs, score.corrections),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          autofocus: true,
          style: FilledButton.styleFrom(minimumSize: const Size(160, 56)),
          onPressed: () => Navigator.pop(context),
          child: const Text(GameTexts.endCloseButton),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => const Positioned(left: 0, top: 0, child: SizedBox.shrink());
}
