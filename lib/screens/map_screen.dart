import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/camera_request.dart';
import '../logic/drive_hints.dart';
import '../logic/drive_hints_feed.dart';
import '../logic/drive_notes.dart';
import '../logic/map_view.dart';
import '../logic/navi_controller.dart';
import '../services/location_service.dart';
import '../services/storage_service.dart';
import '../texts.dart';
import '../traffic_models.dart';
import '../widgets/app_theme.dart';
import '../widgets/destination_sheet.dart';
import '../widgets/drive_hint_badge.dart';
import '../widgets/legend_sheet.dart';
import '../widgets/map_view_sheet.dart';
import '../widgets/measure_height.dart';
import '../widgets/placed_notice.dart';
import '../widgets/traffic_sheet.dart';
import '../widgets/head_up_view.dart';
import '../widgets/navi_map.dart';
import '../widgets/navigation_overlay.dart';
import '../widgets/palette.dart';
import '../widgets/round_button.dart';
import '../widgets/search_panel.dart';

class MapScreen extends StatefulWidget {
  /// Replaceable so tests can put in services that talk to nothing real.
  final NaviController? controller;

  /// Replaceable so tests do not need the phone's motion sensors.
  final DriveHints? driveHints;

  final AutoClose? menu;

  /// Told the appearance the driver chose, so the app can switch its theme.
  final ValueNotifier<Appearance>? appearance;

  const MapScreen(
      {super.key, this.controller, this.driveHints, this.menu, this.appearance});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _searchText = TextEditingController();
  final _searchFocus = FocusNode();
  late final NaviController _c;
  late final bool _ownsController;
  bool _mapReady = false;
  double _mapRotation = 0;
  double _panelHeight = 0;
  late final DriveHints _hints;
  late final AutoClose _menu;
  final _storage = StorageService();
  MapViewSettings _view = const MapViewSettings();
  double? _zoom; // the zoom while navigating, glides towards the target

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _c = widget.controller ?? NaviController();
    _c.onCamera = _onCamera;
    _c.mapCenter = () => _mapReady ? _map.camera.center : null;
    _c.addListener(_syncSearchText);
    _hints = widget.driveHints ?? DriveHints();
    _hints.onBrake = () => _c.say(Texts.brakeAnnouncement);
    _hints.addListener(_onHints);
    _c.addListener(_feedHints);
    _c.noteCenter.dispatcher.onScheduled = _noteScheduled;
    _menu = widget.menu ?? AutoClose();
    _searchFocus.addListener(() => setState(() {}));
    _c.loadStored();
    _storage.mapView().then((v) {
      if (!mounted) return;
      setState(() => _view = v);
      widget.appearance?.value = v.appearance;
    });
    _c.startLocation();
  }

  @override
  void dispose() {
    _c.removeListener(_syncSearchText);
    _c.removeListener(_feedHints);
    _c.noteCenter.dispatcher.onScheduled = null;
    _hints.removeListener(_onHints);
    if (widget.driveHints == null) _hints.dispose();
    if (widget.menu == null) _menu.dispose();
    _c.onCamera = null;
    if (_ownsController) _c.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _feedHints() {
    feedDriveHints(_c, _hints);
    if (!_c.navigating) _menu.close(); // a new drive starts with a closed menu
  }

  /// A note will go to OpenStreetMap in 30 seconds; "undo" holds it back.
  void _noteScheduled(DriveNote note) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text(Texts.osmPendingHint),
        duration: const Duration(seconds: 6),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(context).size.height * 0.25),
        action: SnackBarAction(
            label: Texts.detourUndo, onPressed: () => _c.noteCenter.undo(note.id)),
      ));
  }

  void _onHints() {
    if (mounted) setState(() {});
  }

  /// The field shows what the controller says, e.g. the chosen place.
  void _syncSearchText() {
    final query = _c.search.query;
    // A chosen place closes the keyboard, even if the text did not change.
    if (_c.dest != null && _searchFocus.hasFocus) _searchFocus.unfocus();
    if (_searchText.text == query) return;
    _searchText.text = query;
    if (query.isEmpty) _searchFocus.unfocus();
  }

  // ───────────────────────── Camera ─────────────────────────

  void _onCamera(CameraRequest r) {
    if (!_mapReady) return;
    switch (r.action) {
      case CameraAction.follow:
        _followMe();
      case CameraAction.jumpToMe:
        _map.move(r.point!, 16);
      case CameraAction.showPlace:
        _map.move(r.point!, math.max(_map.camera.zoom, 15));
      case CameraAction.fitRoute:
        _fitRoute();
      case CameraAction.north:
        _map.rotate(0);
    }
  }

  void _followMe() {
    final me = _c.me;
    if (me == null) return;
    if (_c.navigating) {
      final zoom = _zoom = _navZoom();
      final nav = _c.nav;
      final bearing = mapBearing(
          _view.orientation,
          driveBearing(
              heading: _c.heading,
              routeBearing: nav?.routeBearing,
              onRoute: nav != null && !nav.offRoute));
      // Put the own position into the lower third: the map centre lies ahead.
      final size = MediaQuery.of(context).size;
      final mpp = 156543.03392 * math.cos(me.latitude * math.pi / 180) / math.pow(2, zoom);
      // Wide screens: the arrow sits at 62 % of the height, else at 72 %.
      final shift = size.width > size.height ? 0.12 : 0.22;
      final center = const Distance().offset(me, size.height * shift * mpp, bearing);
      _map.moveAndRotate(center, zoom, -bearing);
    } else {
      _map.move(me, math.max(_map.camera.zoom, 15));
    }
  }

  double _navZoom() {
    final target = navZoom(
        mode: _c.engine?.route.mode ?? _c.mode, kmh: _c.speed * 3.6, choice: _view.zoom);
    final now = _zoom;
    return now == null ? target : glideZoom(current: now, target: target);
  }

  void _openMapView() => showMapViewSheet(context, settings: _view, notes: _c.noteSettings, onNotes: _c.setNoteSettings, onChanged: (v) {
        setState(() => _view = v);
        widget.appearance?.value = v.appearance;
        _storage.setMapView(v);
        if (_c.navigating && _c.follow) _followMe();
      });

  void _fitRoute() {
    final r = _c.route;
    if (r == null || !_mapReady) return;
    _map.rotate(0);
    _map.fitCamera(CameraFit.coordinates(
      coordinates: r.points,
      padding: routeFitPadding(MediaQuery.sizeOf(context)),
    ));
  }

  void _onMapReady() {
    _mapReady = true;
    final me = _c.me;
    if (me != null) _map.move(me, 16);
  }

  void _onMapMoved(MapCamera camera, bool byGesture) {
    if (camera.rotation != _mapRotation) setState(() => _mapRotation = camera.rotation);
    if (byGesture) _c.stopFollowing();
  }

  // ───────────────────────── UI ─────────────────────────

  void _openTraffic(RouteTrafficEvent r) => showTrafficSheet(context, r,
      along: _c.along, updated: _c.traffic.report.updated);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final landscape = size.width > size.height;
        final sideSheet = landscape && !_c.navigating && _c.dest != null;
        final column = !landscape
            ? 0.0
            : _c.navigating
                ? bannerColumnWidth(size.width, MediaQuery.paddingOf(context).left)
                : (sideSheet ? _sheetColumn : 0.0);
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Positioned.fill(
                left: column,
                child: NaviMap(
                  controller: _c,
                  mapController: _map,
                  onReady: _onMapReady,
                  onMoved: _onMapMoved,
                  onTap: _searchFocus.unfocus,
                  onTrafficTap: _openTraffic,
                  style: _view.style,
                ),
              ),
              // The head-up view is not operated: no signs, no slider beneath it.
              if (_c.navigating && !_c.headUp)
                Positioned.fill(
                  child: NavigationOverlay(
                    controller: _c,
                    landscape: landscape,
                    panelHeight: _panelHeight,
                    onPanelHeight: _setPanelHeight,
                    onOverview: () {
                      _c.stopFollowing();
                      _fitRoute();
                    },
                    onTraffic: _openTraffic,
                    driveHint: driveHintOf(curve: _hints.curveHint, brake: _hints.brakeHint),
                    menu: _menu,
                    onMapView: _openMapView,
                  ),
                )
              else if (!_c.navigating)
                Positioned.fill(child: _browseUi(context, sideSheet)),
              if (_c.navigating && _c.headUp) Positioned.fill(child: _headUpView()),
              _attribution(context, column, landscape),
            ],
          ),
        );
      },
    );
  }

  void _setPanelHeight(double h) {
    if (h != _panelHeight && mounted) setState(() => _panelHeight = h);
  }

  /// Last child of the stack: nothing can cover it.
  Widget _attribution(BuildContext context, double column, bool landscape) => PlacedNotice(
        column: column,
        landscape: landscape,
        navigating: _c.navigating,
        panelHeight: !landscape && (_c.navigating || _c.dest != null) ? _panelHeight : null,
        withTraffic: _c.traffic.report.events.isNotEmpty,
      );

  Widget _headUpView() {
    return HeadUpView(
      nav: _c.nav,
      mode: _c.engine!.route.mode,
      speed: _c.speed,
      limit: _c.limits.shownLimit,
      limitBlinking: _c.limits.own.blinking,
      over: _c.limits.over,
      brakeHint: _hints.brakeHint,
      gpsLost: _c.gpsLost,
      rerouting: _c.rerouting,
      showHint: !_c.headUpHintSeen,
      onHintSeen: _c.markHeadUpHintSeen,
      onClose: _c.closeHeadUp,
    );
  }

  Widget _browseUi(BuildContext context, bool sideSheet) {
    final pad = MediaQuery.of(context).padding;
    final showList =
        _searchFocus.hasFocus || _c.search.results.isNotEmpty || _c.search.error != null;
    final hasSheet = _c.dest != null && !sideSheet;
    final left = sideSheet ? _sheetColumn : 0.0;
    final float = hasSheet ? _panelHeight + 36 : 32 + pad.bottom;
    final sheet = DestinationSheet(
      controller: _c,
      onSaved: (m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))),
      onShowStep: (p) {
        if (_mapReady) _map.move(p, 17);
      },
    );
    return Stack(children: [
      Positioned(
        top: pad.top + 10,
        left: left + 12,
        right: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchField(controller: _c, text: _searchText, focus: _searchFocus),
            if (showList && _c.dest == null) SearchList(controller: _c),
            if (_c.access != null && _c.access != LocationAccess.granted)
              LocationHint(controller: _c),
          ],
        ),
      ),
      Positioned(
        right: 12,
        bottom: float,
        child: Column(children: [
          if (_mapRotation.abs() > 0.5) ...[
            RoundButton(
              icon: Icons.explore,
              tooltip: 'Nach Norden ausrichten',
              onTap: () => _map.rotate(0),
            ),
            const SizedBox(height: 10),
          ],
          RoundButton(icon: Icons.tune, tooltip: Texts.mapViewTooltip, onTap: _openMapView),
          const SizedBox(height: 10),
          RoundButton(
            icon: Icons.help_outline,
            tooltip: Texts.legendOpen,
            onTap: () => showLegend(context,
                trafficUnavailable: _c.traffic.report.hasError),
          ),
          const SizedBox(height: 10),
          RoundButton(
            icon: _c.follow ? Icons.my_location : Icons.location_searching,
            tooltip: 'Mein Standort',
            onTap: _c.recenter,
            color: _c.follow ? routeBlue : null,
          ),
        ]),
      ),
      if (sideSheet)
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: _sheetColumn,
          child: Material(
            elevation: 8,
            color: context.panelColor,
            child: SafeArea(right: false, child: SingleChildScrollView(child: sheet)),
          ),
        )
      else if (hasSheet)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: MeasureHeight(onHeight: _setPanelHeight, child: sheet),
        ),
    ]);
  }
}

/// Space around the route when it is fitted into view. On wide screens the
/// destination sheet sits beside the map, so little room is needed at the
/// bottom; a padding taller than the map would zoom out to the whole world.
EdgeInsets routeFitPadding(Size size) {
  if (size.width > size.height) return const EdgeInsets.fromLTRB(40, 110, 90, 80);
  return const EdgeInsets.fromLTRB(40, 140, 40, 320);
}

/// Width of the destination column on wide screens.
const _sheetColumn = 340.0;
