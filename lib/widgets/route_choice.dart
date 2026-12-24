import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../route_wish.dart';
import '../services/format.dart';
import '../texts_route_choice.dart';
import 'app_theme.dart';
import 'palette.dart';

const _icons = {
  RouteWish.fastest: Icons.bolt,
  RouteWish.shortest: Icons.straighten,
  RouteWish.easy: Icons.airline_seat_recline_normal,
  RouteWish.economical: Icons.eco,
};

/// The routes to choose from as cards, two in a row (layout: Susi). While the
/// phone still calculates, empty cards hold the places, so nothing jumps.
class RouteChoice extends StatelessWidget {
  final NaviController controller;

  /// Low cards for a small screen.
  final bool compact;
  const RouteChoice({super.key, required this.controller, this.compact = false});

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final cards = <Widget>[
      for (final (i, r) in c.routes.indexed)
        _RouteCard(
            route: r,
            chosen: i == c.selected,
            // One way for all wishes keeps the height the empty cards had.
            height: c.routes.length == 1 && r.wishes.length > 2 ? 2 * _height + _gap : _height,
            onTap: () => c.selectRoute(i)),
      if (c.plan.optionsPending)
        for (final w in RouteWish.values.skip(1))
          _Waiting(wish: w, height: _height),
    ];
    // Large letters: one below the other over the whole width.
    final single = MediaQuery.textScalerOf(context).scale(14) >= 14 * 1.3 || cards.length <= 2;
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += single ? 1 : 2) {
      final pair = !single && i + 1 < cards.length;
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: cards[i]),
          if (pair) ...[const SizedBox(width: _gap), Expanded(child: cards[i + 1])],
        ]),
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, row) in rows.indexed) ...[if (i > 0) const SizedBox(height: _gap), row],
    ]);
  }

  double get _height => compact ? 76 : 84;
}

class _RouteCard extends StatelessWidget {
  final RouteResult route;
  final bool chosen;
  final double height;
  final VoidCallback onTap;
  const _RouteCard({required this.route, required this.chosen, required this.height, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = route, dark = context.isDark;
    final color = !chosen ? context.textColor : (dark ? darkText : ink);
    final edge = dark ? const Color(0xFF8AB4F8) : routeBlue;
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: RouteChoiceTexts.semantics(r.wishes,
          seconds: r.duration, metres: r.distance, lights: r.lights, chosen: chosen),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final w in RouteWish.values)
                    if (r.wishes.contains(w) && r.wishes.length < 3) Icon(_icons[w], size: 16, color: color),
                  if (r.wishes.isNotEmpty) const SizedBox(width: 4),
                  Expanded(
                    child: Text(RouteChoiceTexts.name(r.wishes),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                  ),
                  if (chosen) Icon(Icons.check_circle, size: 16, color: edge),
                ]),
                Text(formatDuration(r.duration),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color)),
                Text(
                    '${formatDistance(r.distance)}'
                    '${r.lights == null ? '' : ' · ${RouteChoiceTexts.lights(r.lights!)}'}',
                    style: TextStyle(fontSize: 14, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The place of a route that is still being calculated.
class _Waiting extends StatelessWidget {
  final RouteWish wish;
  final double height;
  const _Waiting({required this.wish, required this.height});

  @override
  Widget build(BuildContext context) => Semantics(
        // Said once, not for every card.
        label: wish == RouteWish.shortest ? RouteChoiceTexts.pending : null,
        excludeSemantics: true,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: context.raisedColor, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(_icons[wish], size: 16, color: context.softTextColor),
            const SizedBox(width: 4),
            Expanded(
              child: Text(RouteChoiceTexts.names[wish]!,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.softTextColor)),
            ),
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
        ),
      );
}
