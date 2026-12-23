import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import 'app_theme.dart';
import 'maneuver_icon.dart';
import '../texts.dart';
import '../texts_local_route.dart';
import '../texts_offline.dart';
import '../traffic_models.dart';
import 'palette.dart';
import 'road_data_status.dart';
import 'start_drive.dart';
import 'traffic_symbols.dart';

/// Bottom sheet with the destination, the way to travel and the routes.
class DestinationSheet extends StatelessWidget {
  final NaviController controller;
  final void Function(String message) onSaved;
  final void Function(LatLng point) onShowStep;

  const DestinationSheet({
    super.key,
    required this.controller,
    required this.onSaved,
    required this.onShowStep,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.route;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Material(
      elevation: 12,
      color: context.panelColor,
      shape: RoundedRectangleBorder(
        side: context.panelEdge,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.isDark ? darkOutline : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _title(context, c.dest!),
            const SizedBox(height: 10),
            SegmentedButton<TravelMode>(
              segments: const [
                ButtonSegment(value: TravelMode.car, icon: Icon(Icons.directions_car), label: Text('Auto')),
                ButtonSegment(value: TravelMode.bike, icon: Icon(Icons.directions_bike), label: Text('Rad')),
                ButtonSegment(value: TravelMode.foot, icon: Icon(Icons.directions_walk), label: Text('Fuß')),
              ],
              selected: {c.mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => c.setMode(s.first),
            ),
            const SizedBox(height: 10),
            if (c.routing)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (c.waitingForNet && r == null)
              Semantics(
                liveRegion: true,
                label: c.netNote == null
                    ? OfflineTexts.noNetSemantics
                    : '${OfflineTexts.noNetTitle}. ${c.netNote}',
                excludeSemantics: true,
                child: ListTile(
                  leading: const Icon(Icons.cloud_off),
                  title: const Text(OfflineTexts.noNetTitle),
                  subtitle: Text(c.netNote ?? OfflineTexts.noNetDetail),
                ),
              )
            else if (c.routeError != null)
              ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: Text(c.routeError!),
                trailing: TextButton(onPressed: c.calculateRoute, child: const Text('Erneut')),
              )
            else if (r != null) ...[
              if (r.stored)
                Semantics(
                  label: OfflineTexts.savedSemantics,
                  excludeSemantics: true,
                  child: const ListTile(
                    dense: true,
                    leading: Icon(Icons.history),
                    title: Text(OfflineTexts.savedTitle),
                    subtitle: Text(OfflineTexts.savedDetail),
                  ),
                ),
              if (r.offline)
                Semantics(
                  label: LocalRouteTexts.semantics,
                  excludeSemantics: true,
                  child: const ListTile(
                    dense: true,
                    leading: Icon(Icons.smartphone, size: 20),
                    title: Text(LocalRouteTexts.banner),
                    subtitle: Text(LocalRouteTexts.detail),
                  ),
                ),
              if (c.routes.length > 1) _routeChoice(),
              const SizedBox(height: 8),
              ..._closureWarning(context),
              _summary(context, r),
              const RoadDataLine(),
              const SizedBox(height: 10),
              _actions(context),
              if (c.showSteps) _stepsList(context, r),
            ],
          ],
        ),
      ),
    );
  }

  /// Warns before the start when the route runs into a closure.
  List<Widget> _closureWarning(BuildContext context) {
    final closures = [
      for (final r in controller.traffic.ahead(0))
        if (r.blocksRoute) r,
    ];
    if (closures.isEmpty) return const [];
    final first = closures.first;
    final more = closures.length - 1;
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
        decoration: BoxDecoration(
          color: context.isDark ? const Color(0xFF4A1F1C) : const Color(0xFFFCE8E6),
          border: Border.all(color: hazardRed, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const TrafficSymbol(kind: TrafficKind.closure, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Texts.closureOnRoute,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: context.isDark ? const Color(0xFFF6C7C3) : ink)),
                Text(
                  '${first.event.road}, ${formatDistance(first.alongStart)} voraus'
                  '${more > 0 ? ' · +$more weitere' : ''}',
                  style: TextStyle(color: context.isDark ? const Color(0xFFF6C7C3) : ink),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => onShowStep(first.event.position),
            child: const Text('Auf Karte zeigen'),
          ),
        ]),
      ),
    ];
  }

  Widget _title(BuildContext context, Place dest) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(dest.name,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              if (dest.subtitle.isNotEmpty)
                Text(dest.subtitle,
                    style: TextStyle(color: context.softTextColor),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (v) async {
            await controller.saveFavorite(home: v == 'home');
            onSaved(v == 'home' ? 'Als Zuhause gespeichert' : 'Als Arbeit gespeichert');
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'home', child: Text('Als Zuhause speichern')),
            PopupMenuItem(value: 'work', child: Text('Als Arbeit speichern')),
          ],
        ),
      ],
    );
  }

  Widget _routeChoice() {
    final c = controller;
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: c.routes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => ChoiceChip(
          label: Text('${formatDuration(c.routes[i].duration)} · '
              '${formatDistance(c.routes[i].distance)}'),
          selected: i == c.selected,
          onSelected: (_) => c.selectRoute(i),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, RouteResult r) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(formatDuration(r.duration),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: navGreen)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '(${formatDistance(r.distance)}) · Ankunft '
            '${formatClock(DateTime.now().add(Duration(seconds: r.duration.round())))}',
            style: TextStyle(color: context.softTextColor),
          ),
        ),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final c = controller;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: context.isDark ? const Color(0xFF8AB4F8) : routeBlue,
              foregroundColor: context.isDark ? darkSurface : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => startDrive(context, c),
            icon: const Icon(Icons.navigation),
            label: const Text('Starten', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12)),
          onPressed: c.toggleSteps,
          icon: Icon(c.showSteps ? Icons.map : Icons.list),
          label: Text(c.showSteps ? 'Karte' : 'Schritte'),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Fahrt simulieren',
          onPressed: () => c.startNavigation(simulate: true),
          icon: const Icon(Icons.play_circle_outline),
        ),
      ],
    );
  }

  Widget _stepsList(BuildContext context, RouteResult r) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.35),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: r.steps.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final s = r.steps[i];
          return ListTile(
            dense: true,
            leading: Icon(maneuverIcon(s.maneuver)),
            title: Text(instructionFor(s, mode: r.mode)),
            trailing: s.distance > 0 ? Text(formatDistance(s.distance)) : null,
            onTap: () => onShowStep(s.maneuver.location),
          );
        },
      ),
    );
  }
}
