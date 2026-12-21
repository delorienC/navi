import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../texts.dart';
import 'tempo_sign.dart';

/// The grid behind the "Mehr" sign (layout by Susi): the values that are not
/// in the row, as large tiles. A tap sets the value and closes the sheet; a
/// tap beside it closes it without a change.
Future<void> showMoreSigns(
  BuildContext context, {
  required TempoSignState Function(int sign) stateOf,
  required String Function(int sign, TempoSignState state) labelOf,
  required ValueChanged<int> onPick,
  bool landscape = false,
}) {
  final height = landscape ? 64.0 : 72.0;
  return showModalBottomSheet<void>(
    context: context,
    barrierLabel: Texts.moreGridCloseSemantics,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            header: true,
            child: Text(Texts.moreGridTitle, style: Theme.of(sheet).textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, children: [
            for (final sign in moreSigns)
              SizedBox(
                width: 80,
                height: height,
                child: TempoSign(
                  key: ValueKey('more-sign-$sign'),
                  sign: sign,
                  diameter: height - 8,
                  state: stateOf(sign),
                  semanticsLabel: labelOf(sign, stateOf(sign)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onPick(sign);
                  },
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
}
