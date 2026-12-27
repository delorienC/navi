import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/arrow_anchor.dart';
import '../logic/auto_close.dart';
import '../logic/back_to_me.dart';
import '../logic/camera_request.dart';
import '../logic/drive_camera.dart';
import '../logic/drive_hints.dart';
import '../logic/drive_hints_feed.dart';
import '../logic/day_night.dart';
import '../logic/map_view.dart';
import '../logic/navi_controller.dart';
import '../logic/test_log_feed.dart';
import '../services/storage_service.dart';
import '../texts.dart';
import '../traffic_models.dart';
import '../widgets/app_theme.dart';
import '../widgets/browse_buttons.dart';
import '../widgets/destination_sheet.dart';
import '../widgets/drive_glide.dart';
import '../widgets/drive_hint_badge.dart';
import '../widgets/map_corner.dart';
import '../widgets/map_view_sheet.dart';
import '../widgets/measure_height.dart';
import '../widgets/placed_notice.dart';
import '../widgets/traffic_sheet.dart';
import '../widgets/review_gate.dart';
import '../widgets/road_data_gate.dart';
import '../widgets/trip_score_window.dart';
import '../widgets/free_drive_overlay.dart';
import '../widgets/head_up_builder.dart';
import '../widgets/navi_map.dart';
import '../widgets/navigation_overlay.dart';
import '../widgets/note_snack.dart';
import '../widgets/on_turn.dart';
import '../widgets/search_panel.dart';

class MapScreen extends StatefulWidget {
  /// Replaceable so tests can put in services that talk to nothing real.
  final NaviController? controller;

  /// Replaceable so tests do not need the phone's motion sensors.
  final DriveHints? driveHints;
  final AutoClose? menu;

  /// Told the appearance the driver chose, so the app can switch its theme.
  final ValueNotifier<Appearance>? appearance;
  final DayNight? night;

  const MapScreen({super.key, this.controller, this.driveHints, this.menu, this.appearance, this.night});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with SingleTickerProviderStateMixin {
  final _map = MapController();
  final _searchText = TextEditingController();
  final _searchFocus = FocusNode();
  late final NaviController _c;
  late final bool _ownsController;
  bool _mapReady = false, _hadDest = false;
  bool _searching = false; // free drive: the search is open
  double _mapRotation = 0, _panelHeight = 0, _topInset = 0;
  late final DriveGlide _glide = DriveGlide(this)..addListener(_place);
  late final _back = BackToMe(
    driving: () => _driving,
    following: () => _c.follow,
    busy: () => _menu.open || !(ModalRoute.isCurrentOf(context) ?? true),
    onBack: () {
      if (!MediaQuery.disableAnimationsOf(context)) _glide.easeFrom(_map.camera);
      _c.recenter();
    },
  );
  bool _fitted = false; // the route was fitted and the map not moved since
  late final DriveHints _hints;
  late final AutoClose _menu;
  final _storage = StorageService();
  MapViewSettings _view = const MapViewSettings();
  double? _zoom; // the zoom while navigating, glides towards the target

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _c = widget.controller ?? loggedController();
    _c.onCamera = _onCamera;
    _c.mapCenter = () => _mapReady ? _map.camera.center : null;
    _c.addListener(_syncSearchText);
    _hints = widget.driveHints ?? DriveHints();
    _hints.onBrake = () => _c.warn(Texts.brakeAnnouncement);
    _hints.addListener(_onHints);
    _c.addListener(_feedHints);
    _c.noteCenter.dispatcher.onScheduled = (n) {
      if (mounted) showNoteScheduled(context, _c, n);
    };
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
    _back.dispose();
    _glide.dispose();
    if (_ownsController) _c.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _mapTapped() {
    _searchFocus.unfocus();
    if (_searching && _c.search.query.isEmpty && _c.dest == null) setState(() => _searching = false);
  }

  void _feedHints() {
    widget.night?.at = _c.me;
    if (_mapReady && (_glide.isNew(_c) || !_driving)) _feedGlide();
    feedDriveHints(_c, _hints);
    final closed = _hadDest && _c.dest == null && !_searchFocus.hasFocus;
    _hadDest = _c.dest != null;
    if (_searching && (closed || !_c.free.active)) _searching = false;
    if (closed && _c.free.active) _c.recenter(); // driving on: back to the drive view
    if (!_c.navigating) _menu.close(); // a new drive starts with a closed menu
  }

  void _onHints() => mounted ? setState(() {}) : null;

  /// The field shows what the controller says, e.g. the chosen place.
  void _syncSearchText() {
    final query = _c.search.query;
    // A chosen place closes the keyboard, even if the text did not change.
    if (_c.dest != null && _searchFocus.hasFocus) _searchFocus.unfocus();
    if (_searchText.text == query) return;
    _searchText.text = query;
    if (query.isEmpty) _searchFocus.unfocus();
  }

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

  /// A free drive in its drive view (not while searching or choosing a place).
  bool get _freeView => !_c.navigating && _c.free.active && !_searching && _c.dest == null;
  bool get _looking => _c.navigating && _c.parkWays.roaming; // for a place to park
  bool get _driving => _c.navigating || _freeView;

  void _followMe() {
    if (_c.me == null) return;
    if (_driving) {
      if (_glide.pose == null) _feedGlide();
      _place();
    } else {
      _zoom = null; // the next drive starts with its own zoom, north is up
      _map.moveAndRotate(_c.me!, math.max(_map.camera.zoom, 15), 0);
    }
  }

  void _feedGlide() => _glide.feed(
    _c,
    driving: _driving,
    zoom: _driving ? _zoom = _navZoom() : 0,
    bearing: _freeView ? -_map.camera.rotation : null,
    jump: MediaQuery.disableAnimationsOf(context),
  );

  /// Puts the map where the car is shown now.
  void _place() {
    if (!mounted || !_mapReady || !_driving || !_c.follow) return;
    final pad = MediaQuery.paddingOf(context), panel = _freeView ? freeDrivePanel(pad.bottom) : _panelHeight;
    _glide.place(_map, _view.orientation, arrowShift(MediaQuery.sizeOf(context), pad, _topInset, panel));
  }

  double _navZoom() {
    final target = navZoom(mode: _c.engine?.route.mode ?? _c.mode, kmh: _c.speed * 3.6, choice: _view.zoom);
    final wanted = _c.parkWays.on ? parkingZoom(target) : target, now = _zoom;
    return now == null ? wanted : glideZoom(current: now, target: wanted);
  }

  void _openMapView() => showMapViewSheet(
    context,
    settings: _view,
    night: widget.night,
    me: _c.me,
    notes: _c.noteSettings,
    onNotes: _c.setNoteSettings,
    onChanged: _setView,
  );

  void _setView(MapViewSettings v) {
    setState(() => _view = v);
    widget.appearance?.value = v.appearance;
    widget.night?.choice = v.night;
    _storage.setMapView(v);
    if (!_driving || !_c.follow) return;
    _feedGlide();
    _followMe();
  }

  MapCorner _corner({bool narrow = false, bool noticeBeside = false}) => MapCorner(
    narrow: narrow,
    noticeBeside: noticeBeside,
    orientation: _view.orientation,
    onOrientation: (o) {
      _setView(_view.copyWith(orientation: o));
      _c.recenter(); // also when the map was moved by hand: a tap must turn it
    },
    follow: _c.follow,
    onRecenter: _c.recenter,
  );

  void _fitRoute() {
    final r = _c.route;
    if (r == null || !_mapReady) return;
    _map.rotate(0);
    final padding = routeFitPadding(MediaQuery.sizeOf(context), sheet: _c.navigating ? 0 : _panelHeight);
    _map.fitCamera(CameraFit.coordinates(coordinates: r.points, padding: padding));
    _fitted = !_c.navigating;
  }

  void _refit() => _fitted && !_driving && !_c.showSteps ? _fitRoute() : null;

  void _onMapReady() {
    _mapReady = true;
    if (_c.me case final me?) _map.move(me, 16);
  }

  void _onMapMoved(MapCamera camera, bool byGesture) {
    final turned = camera.rotation != _mapRotation;
    _mapRotation = camera.rotation;
    if (turned && !_driving) setState(() {}); // nothing shows it while driving
    if (!byGesture) return;
    _fitted = false;
    _leaveMe();
  }

  /// The map no longer follows; while driving it comes back by itself.
  void _leaveMe({bool overview = false}) {
    _back.left(overview: overview);
    _c.stopFollowing();
  }

  void _openTraffic(RouteTrafficEvent r) =>
      showTrafficSheet(context, r, along: _c.along, updated: _c.traffic.report.updated);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_c, _c.game]),
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final landscape = size.width > size.height;
        final sideSheet = landscape && !_c.navigating && _c.dest != null;
        final column = !landscape
            ? 0.0
            : _driving
            ? bannerColumnWidth(size.width, MediaQuery.paddingOf(context).left)
            : (sideSheet ? sheetColumn + MediaQuery.paddingOf(context).left : 0.0);
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Positioned.fill(
                left: column,
                child: Listener(
                  onPointerDown: (_) => _back.fingerDown(),
                  onPointerUp: (_) => _back.fingerUp(),
                  onPointerCancel: (_) => _back.fingerUp(),
                  child: NaviMap(
                    controller: _c,
                    mapController: _map,
                    onReady: _onMapReady,
                    onMoved: _onMapMoved,
                    onTap: _mapTapped,
                    onTrafficTap: _openTraffic,
                    style: _view.style,
                    night: widget.night,
                    glide: _glide,
                  ),
                ),
              ),
              // The head-up view is not operated: no signs, no slider beneath it.
              if (_c.navigating && !_c.headUp && !_looking)
                Positioned.fill(
                  child: NavigationOverlay(
                    controller: _c,
                    landscape: landscape,
                    panelHeight: _panelHeight,
                    onPanelHeight: _setPanelHeight,
                    onTopInset: _setTopInset,
                    onOverview: () {
                      _leaveMe(overview: true);
                      _fitRoute();
                    },
                    onTraffic: _openTraffic,
                    driveHint: driveHintOf(curve: _hints.curveHint, brake: _hints.brakeHint),
                    menu: _menu,
                    onMapView: _openMapView,
                    corner: _corner,
                    showFine: _view.showFine,
                  ),
                )
              else if (_freeView || _looking)
                Positioned.fill(
                  child: FreeDriveOverlay(
                    controller: _c,
                    landscape: landscape,
                    menu: _menu,
                    corner: _corner,
                    onTopInset: _setTopInset,
                    onSearch: () => setState(() {
                      if (_looking) unawaited(_c.parkWays.toggle());
                      _searching = true;
                      _searchFocus.requestFocus();
                    }),
                    onMapView: _openMapView,
                    driveHint: driveHintOf(curve: _hints.curveHint, brake: _hints.brakeHint),
                    showFine: _view.showFine,
                  ),
                )
              else if (!_c.navigating)
                Positioned.fill(child: _browseUi(context, sideSheet)),
              if (_c.navigating && _c.headUp) Positioned.fill(child: headUpViewOf(_c, _hints)),
              TripScoreWindow.of(_c), ReviewGate(_c), RoadDataGate(_c), // check first, then points
              // Last child but one: nothing can cover it.
              PlacedNotice(
                controller: _c,
                column: column,
                landscape: landscape,
                free: _freeView || _looking,
                panelHeight: _panelHeight,
              ),
              Positioned(
                top: 0,
                child: OnTurn(onTurned: _refit, child: const SizedBox.shrink()),
              ),
            ],
          ),
        );
      },
    );
  }

  void _setPanelHeight(double h) {
    final taller = h > _panelHeight + 1;
    if (h != _panelHeight && mounted) setState(() => _panelHeight = h);
    if (taller) _refit(); // the sheet covers more now
    _setTopInset(_topInset);
  }

  void _setTopInset(double h) {
    _topInset = h;
    if (_mapReady && _driving && _c.follow) _followMe();
  }

  Widget _browseUi(BuildContext context, bool sideSheet) {
    final pad = MediaQuery.of(context).padding;
    final hasSheet = _c.dest != null && !sideSheet;
    final left = sideSheet ? sheetColumn + pad.left : 0.0;
    final float = hasSheet ? _panelHeight + 36 : 32 + pad.bottom;
    final sheet = DestinationSheet(
      controller: _c,
      onSaved: (m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))),
      onShowStep: (p) {
        _fitted = false;
        if (_mapReady) _map.move(p, 16, offset: freeMapCenter(MediaQuery.sizeOf(context), sheet: _panelHeight));
      },
    );
    return Stack(
      children: [
        Positioned(
          top: pad.top + 10,
          left: left + 12,
          right: 12,
          bottom: MediaQuery.viewInsetsOf(context).bottom,
          child: Align(
            alignment: Alignment.topCenter,
            child: SearchArea(controller: _c, text: _searchText, focus: _searchFocus),
          ),
        ),
        if (!SearchArea.listOpen(_c, _searchFocus))
          Positioned(
            top: pad.top + 66,
            right: 12,
            bottom: float, // below the search field
            child: BrowseButtons(
              controller: _c,
              onNorth: _mapRotation.abs() > 0.5 ? () => _map.rotate(0) : null,
              onMapView: _openMapView,
            ),
          ),
        if (sideSheet)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: left,
            child: Material(
              elevation: 8,
              color: context.panelColor,
              child: SafeArea(right: false, bottom: false, child: sheet), // the sheet keeps the bottom free itself
            ),
          )
        else if (hasSheet)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MeasureHeight(onHeight: _setPanelHeight, child: sheet),
          ),
      ],
    );
  }
}
