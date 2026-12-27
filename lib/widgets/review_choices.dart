import 'package:material_ui/material_ui.dart';

import '../logic/game/sign_kind.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'review_picture.dart';

const _limits = [30, 40, 50, 60, 70, 80, 100, 120, 0];

/// "Was war es?": everything an entry can be, numbers first for a limit.
/// Null if closed without a choice.
Future<TripWhat?> chooseWhat(BuildContext context, {required bool numbersFirst}) {
  final numbers = [for (final l in _limits) TripWhat.limit(l)];
  final signs = [
    const TripWhat.town(start: true),
    const TripWhat.town(start: false),
    const TripWhat.works(),
    for (final k in SignKind.values) TripWhat.sign(k),
  ];
  final all = numbersFirst ? [...numbers, ...signs] : [...signs, ...numbers];
  return showModalBottomSheet<TripWhat>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.85,
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(ReviewTexts.chooseTitle, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width > 500 ? 6 : 3,
                  mainAxisExtent: 72 + MediaQuery.textScalerOf(context).scale(40),
                ),
                itemCount: all.length,
                itemBuilder: (context, i) => Semantics(
                  button: true,
                  label: whatName(all[i]),
                  excludeSemantics: true,
                  onTap: () => Navigator.pop(context, all[i]),
                  child: InkWell(
                    key: ValueKey('choice-${whatName(all[i])}'),
                    onTap: () => Navigator.pop(context, all[i]),
                    child: Column(
                      children: [
                        ReviewPicture(all[i], size: 56),
                        const SizedBox(height: 4),
                        Text(
                          whatName(all[i]),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
