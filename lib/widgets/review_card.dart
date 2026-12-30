import 'package:material_ui/material_ui.dart';

import '../logic/trip_review.dart';
import '../texts_camera.dart';
import '../texts_review.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'review_picture.dart';

/// One entry on the page with its large buttons.
class ReviewCard extends StatelessWidget {
  final TripItem item;
  final bool deleted;
  final VoidCallback onRight, onDelete, onMove, onWrong, onUndo;

  /// The name of the road at the entry, null while unknown.
  final String? street;

  const ReviewCard({
    super.key,
    required this.item,
    required this.deleted,
    required this.onRight,
    required this.onDelete,
    required this.onMove,
    required this.onWrong,
    required this.onUndo,
    this.street,
  });

  static const _height = 56.0;

  @override
  Widget build(BuildContext context) {
    final unclear = item.what.kind == TripKind.unclear;
    final weeks = item.weeks;
    final name = weeks != null ? ReviewTexts.staleQuestion : whatName(item.what, noted: item.noted);
    final heard = item.entry.heard, seen = heard == CameraTexts.heard;
    final state = deleted ? ReviewTexts.deleted : (item.checked ? ReviewTexts.checked : null);
    final origin = weeks != null
        ? ReviewTexts.lastSeen(weeks)
        : heard != null
        ? (seen ? heard : ReviewTexts.heard(heard))
        : (item.entry.tapped ? ReviewTexts.tapped : ReviewTexts.automatic);
    // The entry on top, the buttons at the bottom; both scroll if too high.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _head(context, name, origin, state, unclear),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buttons(unclear, seen)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _head(BuildContext context, String name, String origin, String? state, bool unclear) => Semantics(
    container: true,
    label: item.stale
        ? ReviewTexts.staleSemantics(item.weeks!)
        : '${ReviewTexts.entrySemantics(name, item.checked)} $origin',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: unclear
          ? BoxDecoration(
              border: Border.all(color: warnAmber, width: 2),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Row(
        children: [
          ReviewPicture(item.what, size: 64),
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
                Text(origin, style: const TextStyle(fontSize: 16, color: neutralGrey)),
                if (street != null)
                  Text(ReviewTexts.street(street!), style: const TextStyle(fontSize: 16, color: neutralGrey)),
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
                      Text(state, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _buttons(bool unclear, bool seen) => [
    const SizedBox(height: 8),
    if (deleted)
      _quiet(ReviewTexts.undo, ReviewTexts.undo, onUndo)
    else ...[
      Row(
        children: [
          Expanded(
            flex: 6,
            child: unclear
                ? _main(ReviewTexts.pickSign, ReviewTexts.pickSign, onWrong)
                : item.stale
                ? _main(ReviewTexts.staleRight, ReviewTexts.staleRightSemantics, onRight)
                : _main(ReviewTexts.right, ReviewTexts.rightSemantics, onRight),
          ),
          const SizedBox(width: 8),
          Expanded(flex: item.stale ? 6 : 4, child: _danger()),
        ],
      ),
      if (!unclear && !item.stale) ...[
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _quiet(ReviewTexts.move, ReviewTexts.moveSemantics, item.movable ? onMove : null)),
            const SizedBox(width: 8),
            Expanded(
              child: seen
                  ? _quiet(CameraTexts.wrong, CameraTexts.wrongSemantics, onWrong)
                  : _quiet(ReviewTexts.wrong, ReviewTexts.wrongSemantics, onWrong),
            ),
          ],
        ),
      ],
    ],
  ];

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

  Widget _danger() => OutlinedButton(
    style: OutlinedButton.styleFrom(
      foregroundColor: hazardRed,
      side: const BorderSide(color: hazardRed, width: 2),
      minimumSize: _size,
      padding: _pad,
    ),
    onPressed: onDelete,
    child: _label(ReviewTexts.delete, item.stale ? ReviewTexts.staleDeleteSemantics : ReviewTexts.deleteSemantics),
  );

  Widget _quiet(String label, String semantics, VoidCallback? onTap) => FilledButton.tonal(
    style: FilledButton.styleFrom(minimumSize: _size, padding: _pad),
    onPressed: onTap,
    child: _label(label, semantics),
  );
}
