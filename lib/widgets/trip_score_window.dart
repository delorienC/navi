import 'package:material_ui/material_ui.dart';

import '../logic/game/sign_game.dart';
import '../texts_game.dart';

/// Opens the window with the points when a trip with points has ended; the
/// car stands then. A child of the map's stack that takes no room in it.
class TripScoreWindow extends StatefulWidget {
  final SignGame game;

  const TripScoreWindow({super.key, required this.game});

  @override
  State<TripScoreWindow> createState() => _TripScoreWindowState();
}

class _TripScoreWindowState extends State<TripScoreWindow> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.game.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.game.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_open || widget.game.tripScore == null) return;
    _open = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _show())
      ..ensureVisualUpdate();
  }

  Future<void> _show() async {
    final score = widget.game.tripScore;
    if (!mounted || score == null) return;
    await showDialog<void>(context: context, builder: (context) => _dialog(context, score));
    _open = false;
    if (mounted) widget.game.dismissTripScore();
  }

  Widget _dialog(BuildContext context, TripScore score) {
    final detail = GameTexts.tripDetail(score.signs, score.corrections);
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.emoji_events, size: 40),
      title: Semantics(
        label: GameTexts.endSpoken(score.today),
        excludeSemantics: true,
        child: Column(children: [
          const Text(GameTexts.today, style: TextStyle(fontSize: 16)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(GameTexts.points(score.today),
                style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
      content: detail == null
          ? null
          : Text(detail,
              semanticsLabel: GameTexts.tripDetailRead(score.signs, score.corrections),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16)),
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
  Widget build(BuildContext context) =>
      const Positioned(left: 0, top: 0, child: SizedBox.shrink());
}
