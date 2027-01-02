import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/trip_extras.dart';
import '../logic/trip_line.dart';
import '../logic/trip_questions.dart';
import '../logic/trip_review.dart';
import '../services/street_name.dart';
import '../texts_review.dart';
import 'palette.dart';
import 'review_choices.dart';
import 'review_extra_sheet.dart';
import 'review_map.dart';
import 'review_move.dart';
import 'review_picture.dart';
import 'review_place.dart';
import 'review_preview.dart';
import 'review_question.dart';
import 'trip_score_window.dart';

/// "Schilder prüfen": a question for every input of the drive, one below the other as in
/// a messenger, to confirm, delete, move or correct. The next one to answer shows its
/// place on a map. Below them stand those of the last days that are answered, to look at
/// and to change. Only while the car stands: it goes when the car drives off, and
/// nothing is lost.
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

  /// Answered before the page was opened.
  final bool old;
  _Row(this.item, {required this.old});
  final key = GlobalKey();
  bool get open => undo == null && !item.checked;
}

class _ReviewPageState extends State<ReviewPage> {
  late final _c = widget.controller;
  late final _review = TripReview(_c);
  late final List<_Row> _rows = () {
    final rows = [for (final i in _review.items()) _Row(i, old: i.checked)];
    // The answered ones behind, the newest first.
    final old = rows.where((r) => r.old).toList()..sort((a, b) => b.item.entry.when.compareTo(a.item.entry.when));
    return [...rows.where((r) => !r.old), ...old];
  }();
  final _scroll = ScrollController();

  /// The question with the map; -1 when all are answered.
  late int _at = _rows.indexWhere((r) => r.open);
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
    _scroll.dispose();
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
      if (_rows.any((r) => r.open)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(ReviewTexts.keptHint)));
      }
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

  /// To the next question that is open. The page stays when there is none: what was
  /// deleted can still be taken back.
  void _next() {
    final from = _at;
    var next = -1;
    for (var i = 1; i <= _rows.length && next < 0; i++) {
      final n = (from + i) % _rows.length;
      if (_rows[n].open) next = n;
    }
    setState(() => _at = next);
    unawaited(_show(next < 0 ? from : next));
  }

  /// Scrolls to the question [n]. Those far away are not built yet:
  /// it goes about there, and looks again.
  Future<void> _show(int n) async {
    await WidgetsBinding.instance.endOfFrame;
    for (var tries = _rows.length; tries > 0 && mounted && _scroll.hasClients; tries--) {
      final there = _rows[n].key.currentContext;
      if (there != null && there.mounted) {
        // What was just answered stays in view above it.
        return Scrollable.ensureVisible(there, alignment: .12, duration: const Duration(milliseconds: 250));
      }
      final first = _rows.indexWhere((r) => r.key.currentContext != null), p = _scroll.position;
      final each = (p.maxScrollExtent + p.viewportDimension) / _rows.length;
      final to = (p.pixels + (n - first) * each).clamp(0.0, p.maxScrollExtent);
      if (to == p.pixels) return;
      _scroll.jumpTo(to);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  Future<void> _change(int n) async {
    final row = _rows[n];
    _at = n;
    final what = await chooseWhat(context, numbersFirst: row.item.what.kind == TripKind.limit);
    if (what == null || !mounted) return;
    _review.change(row.item, what);
    _refresh();
    _next();
  }

  /// "Ergänzen": a second sign gets a row of its own below.
  Future<void> _extra(int n) async {
    final row = _rows[n];
    final extra = await chooseExtra(context, row.item);
    if (extra == null || !mounted) return;
    _review.complete(row.item, extra);
    _refresh();
    final shown = {for (final r in _rows) r.item.id};
    _rows.insertAll(n + 1, [
      for (final i in _review.items())
        if (!i.stale && !shown.contains(i.id)) _Row(i, old: false),
    ]);
    _at = n;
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

  void _answer(int n, void Function(TripItem item) how) {
    how(_rows[n].item);
    _refresh();
    _at = n;
    _next();
  }

  Widget _question(int n, {required bool mapInside}) {
    final row = _rows[n], street = _street(row.item.at), now = _c.tripInputs.clock;
    return ReviewQuestion(
      key: row.key,
      item: row.item,
      line: tripLine(row.item, now: now, street: street),
      deleted: row.undo != null,
      active: n == _at,
      map: mapInside && n == _at ? _preview(row) : null,
      onTap: () => setState(() => _at = n),
      onRight: () => _answer(n, row.item.entry.kind.question ? _review.yes : _review.confirm),
      onNo: () => _answer(n, _review.no),
      onDelete: () {
        row.undo = _review.delete(row.item);
        _at = n;
        _next();
      },
      onUndo: () => setState(() {
        row.undo!();
        row.undo = null;
        _at = n;
      }),
      onMove: () => setState(() {
        _at = n;
        _moving = row.item.at;
      }),
      onWrong: () => _change(n),
      onExtra: () => _extra(n),
      old: row.old,
    );
  }

  Widget _preview(_Row row) => ReviewPlace(
    key: ValueKey((row.item.id, row.item.at)),
    inputs: _c.tripInputs,
    entry: row.undo == null ? row.item.entry : null,
    name: whatName(row.item.what),
    map: ReviewPreview(row.item, now: _c.tripInputs.clock, street: _street(row.item.at)),
  );

  Widget _moveControls(_Row row) => ReviewMove(
    at: _moving!,
    bearing: row.item.entry.bearing,
    onMoving: (at) => setState(() => _moving = at),
    onHere: () {
      _review.move(row.item, _moving!);
      setState(() {
        _moving = null;
        _refresh();
      });
    },
    onCancel: () => setState(() => _moving = null),
  );

  Widget _intro() {
    final sure = _rows.where((r) => r.open && r.item.plain).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _rows.any((r) => r.open) ? ReviewTexts.intro : ReviewTexts.allAnswered,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
          if (sure > 1) ...[
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: navGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () {
                _review.confirmAll();
                _refresh();
                _next();
              },
              child: Text(
                ReviewTexts.allRight(sure),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _questions({required bool mapInside}) => ListView.separated(
    key: const PageStorageKey('questions'), // back from moving a sign: at the same place
    controller: _scroll,
    itemCount: _rows.length + 1,
    separatorBuilder: (_, _) => const Divider(height: 1),
    itemBuilder: (_, i) {
      if (i == 0) return _intro();
      final n = i - 1, question = _question(n, mapInside: mapInside);
      final row = _rows[n], before = n == 0 ? null : _rows[n - 1];
      if (row.item.stale && !(before?.item.stale ?? false)) return _under(ReviewTexts.staleHeader, null, question);
      if (row.old && !_rows.take(n).any((r) => r.old)) {
        final photos = _rows.any((r) => r.old && r.item.entry.hasPicture);
        return _under(ReviewTexts.answered, photos ? ReviewTexts.answeredNote : null, question);
      }
      return question;
    },
  );

  static Widget _under(String header, String? note, Widget question) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Semantics(
          container: true,
          header: true,
          child: Text(header, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ),
      if (note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(note, style: const TextStyle(fontSize: 16)),
        ),
      question,
    ],
  );

  Widget _bar() {
    const style = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    // Large text stops growing here: the bar must stay in one line.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(88, 56)),
              onPressed: _close,
              child: Text(_rows.any((r) => r.open) ? ReviewTexts.later : ReviewTexts.done, style: style),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: const Text(ReviewTexts.questions, textAlign: TextAlign.center, style: style),
              ),
            ),
            const SizedBox(width: 88), // the title stays in the middle
          ],
        ),
      ),
    );
  }

  Widget _body(bool landscape) {
    final moving = _moving;
    if (moving != null) {
      final row = _rows[_at];
      final map = ReviewMap(
        others: [
          for (final r in _rows)
            if (r != row && r.undo == null) r.item,
        ],
        chosen: row.item,
        moving: moving,
        onMoving: (at) => setState(() => _moving = at),
      );
      return Flex(
        direction: landscape ? Axis.horizontal : Axis.vertical,
        children: [
          if (landscape) Expanded(flex: 40, child: _moveControls(row)),
          Expanded(flex: landscape ? 60 : 55, child: map),
          if (!landscape) Expanded(flex: 45, child: _moveControls(row)),
        ],
      );
    }
    if (!landscape) return _questions(mapInside: true);
    return Row(
      children: [
        Expanded(child: _questions(mapInside: false)),
        Expanded(child: _at < 0 ? const SizedBox.shrink() : _preview(_rows[_at])),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          _bar(),
          Expanded(child: _body(MediaQuery.orientationOf(context) == Orientation.landscape)),
        ],
      ),
    ),
  );
}
