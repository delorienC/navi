import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_moves.dart';
import '../logic/trip_review.dart';
import '../services/street_name.dart';
import '../texts_review.dart';
import 'palette.dart';
import 'review_card.dart';
import 'review_choices.dart';
import 'review_map.dart';
import 'review_picture.dart';
import 'trip_score_window.dart';

/// "Schilder prüfen": every input of the drive on a map and as a card, to
/// confirm, delete, move or correct. Only while the car stands: it goes when
/// the car drives off, and nothing is lost.
class ReviewPage extends StatefulWidget {
  final NaviController controller;

  /// The name of the road at a place.
  final Future<String?> Function(LatLng at) street;

  const ReviewPage(this.controller, {super.key, this.street = streetAt});

  /// The page goes this long after the car began to drive.
  static const leaveAfter = Duration(seconds: 2);

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

/// A row of the page; a deleted one stays until the page is closed.
class _Row {
  TripItem item;
  Undo? undo;
  _Row(this.item);
  bool get open => undo == null && !item.checked;
}

class _ReviewPageState extends State<ReviewPage> {
  late final _c = widget.controller;
  late final _review = TripReview(_c);
  late final List<_Row> _rows = [
    for (final i in _review.items())
      if (!i.checked) _Row(i),
  ];
  int _at = 0;
  bool _list = false;
  LatLng? _moving;
  Timer? _leave;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onDrive);
  }

  @override
  void dispose() {
    _leave?.cancel();
    _c.removeListener(_onDrive);
    super.dispose();
  }

  void _onDrive() {
    if (_c.speed < TripScoreWindow.standingBelow) {
      _leave?.cancel();
      _leave = null;
      return;
    }
    _leave ??= Timer(ReviewPage.leaveAfter, () {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(ReviewTexts.keptHint)));
      _close();
    });
  }

  void _close() {
    // Also closes a sheet that lies over the page.
    final route = ModalRoute.of(context)!;
    Navigator.of(context)
      ..popUntil((r) => r == route)
      ..pop();
  }

  /// Reads the rows that are not deleted afresh from the data.
  void _refresh() {
    for (final row in _rows) {
      if (row.undo != null) continue;
      final now = _review.again(row.item);
      if (now != null) row.item = now;
    }
  }

  /// To the next open row; the page is done when there is none.
  void _next() {
    for (var i = 1; i <= _rows.length; i++) {
      final n = (_at + i) % _rows.length;
      if (_rows[n].open) return setState(() => _at = n);
    }
    _close();
  }

  void _step(int by) {
    final n = _at + by;
    if (n >= 0 && n < _rows.length) setState(() => _at = n);
  }

  Future<void> _change() async {
    final row = _rows[_at];
    final what = await chooseWhat(context, numbersFirst: row.item.what.kind == TripKind.limit);
    if (what == null || !mounted) return;
    _review.change(row.item, what);
    _refresh();
    _next();
  }

  final _streets = <LatLng, String?>{};

  /// Looked up once per place; shown when it is there.
  String? _street(LatLng at) {
    if (!_streets.containsKey(at)) {
      _streets[at] = null;
      unawaited(
        widget.street(at).then((name) {
          if (mounted && name != null) setState(() => _streets[at] = name);
        }),
      );
    }
    return _streets[at];
  }

  Widget _card(_Row row) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragEnd: (d) => _step((d.primaryVelocity ?? 0) < 0 ? 1 : -1),
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: ReviewCard(
        key: ValueKey(row.item.id),
        item: row.item,
        street: _street(row.item.at),
        deleted: row.undo != null,
        onRight: () {
          _review.confirm(row.item);
          _refresh();
          _next();
        },
        onDelete: () {
          setState(() => row.undo = _review.delete(row.item));
          if (_rows.any((r) => r.open)) _next();
        },
        onUndo: () => setState(() {
          row.undo!();
          row.undo = null;
        }),
        onMove: () => setState(() => _moving = row.item.at),
        onWrong: _change,
      ),
    ),
  );

  Widget _moveControls(_Row row) {
    void shift(double m) => setState(() => _moving = pointAhead(_moving!, row.item.entry.bearing ?? 0, m));
    const size = Size(0, 56);
    const text = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    Widget button(String label, VoidCallback onTap, {Color? color}) => Expanded(
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: size,
          backgroundColor: color ?? neutralGrey,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.all(6),
        ),
        onPressed: onTap,
        child: Text(label, textAlign: TextAlign.center, style: text),
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          const Text(ReviewTexts.moveHint, textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              button(ReviewTexts.back10, () => shift(-10)),
              const SizedBox(width: 8),
              button(ReviewTexts.forward10, () => shift(10)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              button(ReviewTexts.here, () {
                _review.move(row.item, _moving!);
                setState(() {
                  _moving = null;
                  _refresh();
                });
              }, color: navGreen),
              const SizedBox(width: 8),
              button(ReviewTexts.cancel, () => setState(() => _moving = null)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _allList() {
    final open = _rows.where((r) => r.open && !r.item.stale && r.item.what.kind != TripKind.unclear).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: navGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: open == 0
                ? null
                : () {
                    _review.confirmAll();
                    setState(_refresh);
                    if (!_rows.any((r) => r.open)) _close();
                  },
            child: Text(ReviewTexts.allRight(open), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (var i = 0; i < _rows.length; i++) ...[
                if (_rows[i].item.stale && (i == 0 || !_rows[i - 1].item.stale))
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(ReviewTexts.staleHeader, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ListTile(
                  minTileHeight: 56,
                  leading: ReviewPicture(_rows[i].item.what, size: 40),
                  title: Text(
                    whatName(_rows[i].item.what, noted: _rows[i].item.noted),
                    style: TextStyle(
                      fontSize: 18,
                      decoration: _rows[i].undo != null ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Text(
                    _rows[i].undo != null
                        ? ReviewTexts.deleted
                        : (_rows[i].item.checked ? ReviewTexts.checked : ReviewTexts.unchecked),
                    style: const TextStyle(fontSize: 16),
                  ),
                  onTap: () => setState(() {
                    _at = i;
                    _list = false;
                  }),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _bar() {
    const style = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    Widget side(String label, VoidCallback onTap, [String? semantics]) => TextButton(
      style: TextButton.styleFrom(minimumSize: const Size(88, 56)),
      onPressed: onTap,
      child: Text(label, semanticsLabel: semantics, style: style),
    );
    // Large text stops growing here: the bar must stay in one line.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            side(_rows.any((r) => r.open) ? ReviewTexts.later : ReviewTexts.done, _close),
            Expanded(
              child: Text(
                _rows.isEmpty ? ReviewTexts.title : ReviewTexts.progress(_at + 1, _rows.length),
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
            side(
              _list ? ReviewTexts.one : ReviewTexts.all,
              () => setState(() {
                _list = !_list;
                _moving = null;
              }),
              _list ? ReviewTexts.oneSemantics : ReviewTexts.allSemantics,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final row = _rows.isEmpty ? null : _rows[_at];
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final map = ReviewMap(
      items: [
        for (final r in _rows)
          if (r.undo == null) r.item,
      ],
      chosen: row?.item,
      moving: _moving,
      onMoving: (at) => setState(() => _moving = at),
      onTap: (item) => setState(() {
        if (_moving == null) _at = _rows.indexWhere((r) => r.item.id == item.id);
      }),
    );
    final below = row == null ? const SizedBox.shrink() : (_moving == null ? _card(row) : _moveControls(row));
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _bar(),
            Expanded(
              child: _list
                  ? _allList()
                  : Flex(
                      direction: landscape ? Axis.horizontal : Axis.vertical,
                      children: [
                        if (landscape) Expanded(flex: 40, child: below),
                        Expanded(flex: landscape ? 60 : 55, child: map),
                        if (!landscape) Expanded(flex: 45, child: below),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
