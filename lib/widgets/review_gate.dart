import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'palette.dart';
import 'review_page.dart';
import 'trip_score_window.dart';

/// Asks to check the inputs when a drive has ended and the car stands, and
/// opens the page from the menu. A child of the map's stack without room in it.
class ReviewGate extends StatefulWidget {
  final NaviController controller;

  const ReviewGate(this.controller, {super.key});

  @override
  State<ReviewGate> createState() => _ReviewGateState();
}

class _ReviewGateState extends State<ReviewGate> {
  late final _c = widget.controller;
  late final _review = TripReview(_c);
  Route<bool>? _question;
  Timer? _expiry;
  bool _busy = false; // the page is open
  bool _due = false; // a look after this frame is planned
  bool _driving = false;

  @override
  void initState() {
    super.initState();
    _driving = _c.navigating || _c.free.active;
    _c.addListener(_later);
    _later();
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _c.removeListener(_later);
    super.dispose();
  }

  void _later() {
    if (_due) return;
    _due = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _look())
      ..ensureVisualUpdate();
  }

  void _look() {
    _due = false;
    if (!mounted) return;
    final inputs = _c.tripInputs;
    final driving = _c.navigating || _c.free.active;
    final started = driving && !_driving;
    _driving = driving;
    if (inputs.wanted) {
      inputs.want(false);
      if (_c.speed >= TripScoreWindow.standingBelow) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(ReviewTexts.standOnly)));
      } else {
        _open();
      }
      return;
    }
    if (!inputs.asking || _busy) return;
    if (started || (_question != null && _c.speed > TripScoreWindow.movingFrom)) return _drop();
    if (_question != null || _c.speed >= TripScoreWindow.standingBelow) {
      _expiry ??= Timer(TripScoreWindow.keptFor, _drop);
      return;
    }
    _ask();
  }

  /// No question any more; the entries stay and are found in the menu.
  void _drop() {
    _expiry?.cancel();
    _expiry = null;
    final q = _question;
    _question = null;
    if (mounted && q != null && q.isActive) Navigator.of(context, rootNavigator: true).removeRoute(q);
    _c.tripInputs.ask(false);
  }

  Future<void> _ask() async {
    final open = _review.open;
    if (open == 0) return _drop();
    _expiry?.cancel();
    _expiry = null;
    final route = _question = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(ReviewTexts.finished(open), textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text(ReviewTexts.later, style: TextStyle(fontSize: 18)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: navGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size(140, 56),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(ReviewTexts.check, style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
    final check = await Navigator.of(context, rootNavigator: true).push(route);
    if (_question != route || !mounted) return;
    _question = null;
    check == true ? _open() : _drop();
  }

  Future<void> _open() async {
    if (_busy) return;
    _busy = true;
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => ReviewPage(_c)));
    _busy = false;
    _c.tripInputs.dropChecked();
    if (mounted) _drop();
  }

  @override
  Widget build(BuildContext context) => const Positioned(left: 0, top: 0, child: SizedBox.shrink());
}
