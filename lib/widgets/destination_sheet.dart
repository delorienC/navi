import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import '../texts_screen.dart';
import 'app_theme.dart';
import 'maneuver_icon.dart';
import '../texts.dart';
import '../texts_local_route.dart';
import '../texts_offline.dart';
import '../traffic_models.dart';
import 'mode_choice.dart';
import 'palette.dart';
import 'place_menu.dart';
import 'road_data_status.dart';
import 'route_choice.dart';
import 'start_drive.dart';
import 'traffic_symbols.dart';

/// Bottom sheet with the destination, the way to travel and the routes.
class DestinationSheet extends StatelessWidget {
  final NaviController controller;
  final void Function(String message) onSaved;
  final void Function(LatLng point) onShowStep;

  const DestinationSheet({super.key, required this.controller, required this.onSaved, required this.onShowStep});

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return screen.width > screen.height ? _beside(context) : _below(context);
  }

  /// Landscape: a column beside the map, as high as the parent allows. The
  /// buttons always stay, everything between title and buttons scrolls.
  Widget _beside(BuildContext context) {
    final c = controller, r = c.route;
    final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    const beside = EdgeInsets.only(right: 8); // room for the scroll bar
    final ready = r != null && !c.routing && c.routeError == null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 8, 8 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!large) Padding(padding: beside.copyWith(bottom: 8), child: _title(context, c.dest!, small: true)),
          Expanded(
            child: _Scrolled(
              bar: ready,
              child: Padding(
                padding: beside,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (large) ...[_title(context, c.dest!, small: true), const SizedBox(height: 8)],
                    ModeChoice(mode: c.mode, iconsOnly: true, onMode: c.setMode),
                    const SizedBox(height: 8),
                    if (!ready)
                      ?_state(context)
                    else if (c.showSteps)
                      _stepsList(context, r, whole: true)
                    else
                      _routes(context, r, compact: true),
                  ],
                ),
              ),
            ),
          ),
          if (ready) Padding(padding: beside.copyWith(top: 8), child: _actions(context)),
        ],
      ),
    );
  }

  Widget _below(BuildContext context) {
    final c = controller;
    final r = c.route;
    final bottom = MediaQuery.of(context).padding.bottom;
    final screen = MediaQuery.sizeOf(context);
    // Little height: less around the routes, so they and the map stay seen.
    final low = screen.height < 700;
    // The scenic card below the others: a little of it is seen, too.
    final tight = low && c.plan.anyNice && MediaQuery.textScalerOf(context).scale(14) < 14 * 1.3;
    return Material(
      elevation: 12,
      color: context.panelColor,
      shape: RoundedRectangleBorder(
        side: context.panelEdge,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(260, screen.height - (tight ? 180 : 240))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!low)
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
              if (!low) const SizedBox(height: 10),
              _title(context, c.dest!),
              const SizedBox(height: 10),
              ModeChoice(mode: c.mode, iconsOnly: low, onMode: c.setMode),
              const SizedBox(height: 10),
              if (_state(context) case final state?)
                state
              else if (r != null) ...[
                // The middle scrolls if it does not fit; "Starten" always stays.
                Flexible(
                  child: c.showSteps
                      ? _stepsList(context, r)
                      : _Scrolled(
                          bar: c.plan.anyNice,
                          child: _routes(context, r, compact: low),
                        ),
                ),
                const SizedBox(height: 10),
                _actions(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Instead of the routes: calculating, no network, an error. Else null.
  Widget? _state(BuildContext context) {
    final c = controller;
    if (c.routing) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (c.waitingForNet && c.route == null) {
      return Semantics(
        liveRegion: true,
        label: c.netNote == null ? OfflineTexts.noNetSemantics : '${OfflineTexts.noNetTitle}. ${c.netNote}',
        excludeSemantics: true,
        child: ListTile(
          leading: const Icon(Icons.cloud_off),
          title: const Text(OfflineTexts.noNetTitle),
          subtitle: Text(c.netNote ?? OfflineTexts.noNetDetail),
        ),
      );
    }
    if (c.routeError != null) {
      return ListTile(
        leading: const Icon(Icons.error_outline, color: Colors.red),
        title: Text(c.routeError!),
        trailing: TextButton(onPressed: c.calculateRoute, child: const Text(ScreenTexts.retry)),
      );
    }
    return null;
  }

  Widget _routes(BuildContext context, RouteResult r, {required bool compact}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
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
      RouteChoice(controller: controller, compact: compact, onShow: onShowStep),
      const SizedBox(height: 8),
      ..._closureWarning(context),
      const RoadDataLine(),
    ],
  );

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
        child: Row(
          children: [
            const TrafficSymbol(kind: TrafficKind.closure, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Texts.closureOnRoute,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: context.isDark ? const Color(0xFFF6C7C3) : ink,
                    ),
                  ),
                  Text(
                    '${first.event.road}, ${ScreenTexts.ahead(formatDistance(first.alongStart))}'
                    '${more > 0 ? ' · ${ScreenTexts.more(more)}' : ''}',
                    style: TextStyle(color: context.isDark ? const Color(0xFFF6C7C3) : ink),
                  ),
                ],
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
              onPressed: () => onShowStep(first.event.position),
              child: const Text(ScreenTexts.showOnMap),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _title(BuildContext context, Place dest, {bool small = false}) {
    final r = controller.route;
    final under = [
      if (r != null && !controller.routing)
        ScreenTexts.arrivalAt(formatClock(DateTime.now().add(Duration(seconds: r.duration.round())))),
      if (dest.subtitle.isNotEmpty) dest.subtitle,
    ].join(' · ');
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dest.name,
                style: TextStyle(fontSize: small ? 18 : 20, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (under.isNotEmpty)
                Text(
                  under,
                  style: TextStyle(fontSize: small ? 13 : null, color: context.softTextColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        PlaceMenu(controller: controller, onSaved: onSaved),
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
            label: const Text(ScreenTexts.start, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(width: 8),
        // Large letters leave room for one word only: "Starten".
        if (MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3)
          IconButton.outlined(
            tooltip: c.showSteps ? Texts.menuMapView : ScreenTexts.steps,
            onPressed: c.toggleSteps,
            icon: Icon(c.showSteps ? Icons.map : Icons.list),
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12)),
            onPressed: c.toggleSteps,
            icon: Icon(c.showSteps ? Icons.map : Icons.list),
            label: Text(c.showSteps ? Texts.menuMapView : ScreenTexts.steps),
          ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: ScreenTexts.simulate,
          onPressed: () => c.startNavigation(simulate: true),
          icon: const Icon(Icons.play_circle_outline),
        ),
      ],
    );
  }

  Widget _stepsList(BuildContext context, RouteResult r, {bool whole = false}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      // [whole]: the column around it scrolls.
      constraints: whole ? null : BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.35),
      child: ListView.separated(
        shrinkWrap: true,
        padding: whole ? EdgeInsets.zero : null,
        physics: whole ? const NeverScrollableScrollPhysics() : null,
        itemCount: r.steps.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final s = r.steps[i];
          return ListTile(
            dense: true,
            leading: ManeuverIcon(s.maneuver),
            title: Text(instructionFor(s, mode: r.mode)),
            trailing: s.distance > 0 ? Text(formatDistance(s.distance)) : null,
            onTap: () => onShowStep(s.maneuver.location),
          );
        },
      ),
    );
  }
}

/// Scrolls; with [bar] one sees that there is more below.
class _Scrolled extends StatefulWidget {
  final bool bar;
  final Widget child;
  const _Scrolled({required this.bar, required this.child});

  @override
  State<_Scrolled> createState() => _ScrolledState();
}

class _ScrolledState extends State<_Scrolled> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: widget.bar,
    child: SingleChildScrollView(controller: _scroll, child: widget.child),
  );
}
