import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../route_scenes.dart';
import '../services/format.dart';
import '../texts_scenic.dart';
import 'app_theme.dart';

const sightIcons = {
  SightKind.view: Icons.landscape,
  SightKind.castle: Icons.castle,
  SightKind.town: Icons.location_city,
  SightKind.monument: Icons.account_balance,
};

const _stopIcons = {
  SightStop.pass: Icons.visibility,
  SightStop.halt: Icons.local_parking,
  SightStop.walk: Icons.directions_walk,
};

/// A sight in a row: what it is, on which side, whether one can stop, and how
/// far on the route it comes.
class SightRow extends StatelessWidget {
  final SightOnWay sight;
  final VoidCallback? onTap;
  const SightRow({super.key, required this.sight, this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = sight, how = ScenicTexts.how(s), mark = _stopIcons[s.stop];
    return MergeSemantics(
      child: ListTile(
        minTileHeight: 56,
        leading: Icon(sightIcons[s.kind], color: context.etaColor),
        title: Text(ScenicTexts.name(s), maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: how.isEmpty
            ? null
            : Text.rich(
                TextSpan(
                  children: [
                    if (mark != null)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(mark, size: 16, color: context.softTextColor),
                        ),
                      ),
                    TextSpan(text: how),
                  ],
                ),
              ),
        trailing: Text(formatDistance(s.along), style: const TextStyle(fontSize: 14)),
        onTap: onTap,
      ),
    );
  }
}

/// All sights of the scenic route in the order of the way. [onShow] shows a
/// place on the map.
Future<void> showSights(BuildContext context, RouteScenes scenes, void Function(LatLng at)? onShow) {
  final sights = scenes.toList;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(ScenicTexts.list, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            ),
            Flexible(
              child: Scrollbar(
                child: ListView.builder(
                  shrinkWrap: true,
                  primary: true,
                  itemCount: sights.length + 1,
                  itemBuilder: (_, i) => i == sights.length
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(ScenicTexts.note, style: TextStyle(fontSize: 13, color: ctx.softTextColor)),
                        )
                      : SightRow(
                          sight: sights[i],
                          onTap: onShow == null
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  onShow(sights[i].at);
                                },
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

/// One sight, tapped on the map.
Future<void> showSight(BuildContext context, SightOnWay sight) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 480),
  builder: (_) => SafeArea(child: SightRow(sight: sight)),
);
