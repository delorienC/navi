import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/format.dart';
import '../texts_route_choice.dart';
import '../texts_scenic.dart';
import 'app_theme.dart';
import 'palette.dart';

/// The scenic route below the other cards, over the whole width (layout: Susi).
class ScenicCard extends StatelessWidget {
  final RouteResult route;
  final bool chosen;
  final double height;
  final VoidCallback onTap;
  const ScenicCard(
      {super.key, required this.route, required this.chosen, required this.height, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = route, dark = context.isDark;
    final color = !chosen ? context.textColor : (dark ? darkText : ink);
    final edge = dark ? const Color(0xFF8AB4F8) : routeBlue;
    final large = MediaQuery.textScalerOf(context).scale(14) >= 14 * 1.3;
    final spoken = RouteChoiceTexts.spokenLengths(seconds: r.duration, metres: r.distance);
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: ScenicTexts.semantics(r.scenes!, time: spoken.time, way: spoken.way, chosen: chosen),
      child: Material(
        color: !chosen ? context.raisedColor : (dark ? const Color(0xFF2F4A75) : const Color(0xFFE8F0FE)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(width: 2, color: chosen ? edge : Colors.transparent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.landscape, size: 16, color: context.etaColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(RouteChoiceTexts.scenic,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                    ),
                  ]),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text.rich(TextSpan(
                          text: formatDuration(r.duration),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color),
                          children: [
                            TextSpan(
                                text: ' · ${formatDistance(r.distance)}',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400)),
                          ])),
                    ),
                    if (chosen) ...[const SizedBox(width: 4), Icon(Icons.check_circle, size: 16, color: edge)],
                  ]),
                ]),
                const SizedBox(height: 2),
                Text(ScenicTexts.line(r.scenes!),
                    maxLines: large ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The place of the scenic route while it is looked for, or when there is
/// none: as high as the card, so nothing jumps.
class ScenicPlace extends StatelessWidget {
  final bool searching, dark;
  final double height;
  const ScenicPlace({super.key, required this.searching, required this.dark, required this.height});

  @override
  Widget build(BuildContext context) {
    final text = searching ? ScenicTexts.pending : (dark ? ScenicTexts.noneDark : ScenicTexts.none);
    return Semantics(
      label: searching ? text : (dark ? ScenicTexts.noneDarkSemantics : ScenicTexts.noneSemantics),
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: context.raisedColor, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(Icons.landscape, size: 16, color: context.softTextColor),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(fontSize: 14, color: context.softTextColor))),
          if (searching) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
      ),
    );
  }
}
