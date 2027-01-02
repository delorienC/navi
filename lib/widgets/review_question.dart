import 'package:material_ui/material_ui.dart';

import '../logic/trip_line.dart';
import '../logic/trip_review.dart';
import '../logic/trip_way.dart';
import '../texts_camera.dart';
import '../texts_review.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'review_picture.dart';

/// One question on the page with its large buttons; the next one to answer ([active])
/// also shows its place on a map.
class ReviewQuestion extends StatelessWidget {
  final TripItem item;
  final bool deleted, active;

  /// The place on a map, null where it is shown beside the list.
  final Widget? map;
  final VoidCallback onRight, onNo, onDelete, onMove, onWrong, onExtra, onUndo, onTap;

  /// Answered before the page was opened: only its name, place and time, until it is tapped.
  final bool old;

  /// Where, when and which way the car drove.
  final String line;

  const ReviewQuestion({
    super.key,
    required this.item,
    required this.deleted,
    required this.active,
    required this.line,
    required this.onRight,
    required this.onNo,
    required this.onDelete,
    required this.onMove,
    required this.onWrong,
    required this.onExtra,
    required this.onUndo,
    required this.onTap,
    this.map,
    this.old = false,
  });

  static const _height = 56.0, mapHeight = 180.0;

  /// From this text size on the buttons stand below each other.
  static const _largeText = 1.3;

  @override
  Widget build(BuildContext context) {
    final unclear = item.what.kind == TripKind.unclear, short = old && !active && !deleted;
    final name = switch (item.entry.kind) {
      TripKind.asked when item.checked && !active => CameraTexts.notEntered(whatName(item.what)),
      TripKind.asked => ReviewTexts.askedQuestion(item.what.limit!),
      TripKind.gone => ReviewTexts.goneQuestion,
      TripKind.aside => CameraTexts.notEntered(whatName(item.what)),
      _ => item.stale ? ReviewTexts.staleQuestion : whatName(item.what, noted: item.noted),
    };
    final heard = item.entry.heard, seen = heard == CameraTexts.heard;
    final origin = item.stale || short || item.entry.kind == TripKind.gone
        ? null
        : heard != null
        ? (seen ? readLine(item) ?? heard : ReviewTexts.heard(heard))
        : (item.entry.tapped ? ReviewTexts.tapped : ReviewTexts.automatic);
    final map = this.map;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _head(context, name, origin, unclear),
              if (active && map != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(height: mapHeight, child: map),
                ),
              if (active && map != null && drivenWay(item).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  // The map says it, too.
                  child: ExcludeSemantics(
                    child: Text(ReviewTexts.wayNote, style: TextStyle(fontSize: 14, color: context.softTextColor)),
                  ),
                ),
              // An answered one keeps its place; a tap brings its buttons back.
              if (deleted || active || !item.checked)
                ..._buttons(context, unclear, seen, MediaQuery.textScalerOf(context).scale(10) / 10 >= _largeText),
            ],
          ),
        ),
      ),
    );
  }

  Widget _head(BuildContext context, String name, String? origin, bool unclear) {
    final soft = TextStyle(fontSize: 16, color: context.softTextColor);
    final second = item.entry.extra?.second;
    final extra = extraLine(item.entry.extra, second: second == null ? null : whatName(second));
    final unread = item.entry.plateUnread;
    final state = deleted ? ReviewTexts.deleted : (item.checked ? ReviewTexts.checked : null);
    return Semantics(
      container: true,
      label: [
        deleted
            ? ReviewTexts.deletedSemantics(name)
            : item.stale
            ? ReviewTexts.staleSemantics(item.weeks!)
            : ReviewTexts.entrySemantics(name, item.checked),
        ?origin,
        if (unread) ExtraTexts.unreadSemantics,
        ?extra,
        line,
      ].join(' '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: unclear
            ? BoxDecoration(
                border: Border.all(color: warnAmber, width: 2),
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Row(
          children: [
            const SizedBox(width: 4),
            ReviewPicture(item.what, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      decoration: deleted ? TextDecoration.lineThrough : null,
                      color: context.textColor,
                    ),
                  ),
                  Text(line, style: soft),
                  if (origin != null) Text(origin, style: soft),
                  if (extra != null)
                    Text(
                      extra,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.textColor),
                    ),
                  if (unread) _unread(context),
                  if (state != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          deleted ? Icons.delete : Icons.check_circle,
                          size: 20,
                          color: deleted ? hazardRed : navGreen,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(state, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unread(BuildContext context) => Row(
    children: [
      Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: warnAmber),
        child: const Icon(Icons.question_mark, size: 14, color: ink),
      ),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          ExtraTexts.unread,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.textColor),
        ),
      ),
    ],
  );

  List<Widget> _buttons(BuildContext context, bool unclear, bool seen, bool below) => [
    const SizedBox(height: 8),
    if (deleted)
      _quiet(ReviewTexts.undo, ReviewTexts.undo, onUndo)
    else if (item.entry.kind == TripKind.asked)
      _pair(
        below,
        _main(ReviewTexts.yes, ReviewTexts.yesSemantics(item.what.limit!), onRight),
        _quiet(ReviewTexts.no, ReviewTexts.noSemantics, onNo),
      )
    else if (item.entry.kind == TripKind.gone)
      _pair(
        below,
        _main(ReviewTexts.gone, ReviewTexts.goneSemantics, onRight),
        _quiet(ReviewTexts.staleRight, ReviewTexts.stillThereSemantics, onNo),
      )
    else ...[
      _pair(
        below,
        unclear
            ? _main(ReviewTexts.pickSign, ReviewTexts.pickSign, onWrong)
            : item.stale
            ? _main(ReviewTexts.staleRight, ReviewTexts.staleRightSemantics, onRight)
            : _main(ReviewTexts.right, ReviewTexts.rightSemantics, onRight),
        _danger(context.dangerColor),
      ),
      if (!unclear && !item.stale) ...[
        const SizedBox(height: 8),
        _pair(
          below,
          _quiet(ReviewTexts.move, ReviewTexts.moveSemantics, item.movable ? onMove : null),
          seen
              ? _quiet(CameraTexts.wrong, CameraTexts.wrongSemantics, onWrong)
              : _quiet(ReviewTexts.wrong, ReviewTexts.wrongSemantics, onWrong),
        ),
      ],
    ],
    if (!deleted && item.completable) ...[
      const SizedBox(height: 8),
      _quiet(ExtraTexts.button, ExtraTexts.buttonSemantics, onExtra, icon: Icons.add),
    ],
  ];

  /// Two buttons beside each other, or [below] each other.
  Widget _pair(bool below, Widget a, Widget b) => below
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 8), b])
      : Row(
          children: [
            Expanded(child: a),
            const SizedBox(width: 8),
            Expanded(child: b),
          ],
        );

  static const _text = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
  static const _size = Size(0, _height);
  static const _pad = EdgeInsets.symmetric(horizontal: 8, vertical: 6);

  Widget _label(String label, String semantics) =>
      Text(label, semanticsLabel: semantics, textAlign: TextAlign.center, style: _text);

  Widget _main(String label, String semantics, VoidCallback onTap) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: navGreen,
      foregroundColor: Colors.white,
      minimumSize: _size,
      padding: _pad,
    ),
    onPressed: onTap,
    child: _label(label, semantics),
  );

  Widget _danger(Color red) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      foregroundColor: red,
      side: BorderSide(color: red, width: 2),
      minimumSize: _size,
      padding: _pad,
    ),
    onPressed: onDelete,
    child: _label(ReviewTexts.delete, item.stale ? ReviewTexts.staleDeleteSemantics : ReviewTexts.deleteSemantics),
  );

  Widget _quiet(String label, String semantics, VoidCallback? onTap, {IconData? icon}) => FilledButton.tonalIcon(
    style: FilledButton.styleFrom(minimumSize: _size, padding: _pad),
    onPressed: onTap,
    icon: icon == null ? null : Icon(icon),
    label: _label(label, semantics),
  );
}
