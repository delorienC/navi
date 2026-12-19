import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models.dart';
import '../services/api_config.dart';
import '../services/format.dart';
import '../services/geo_math.dart';
import '../services/geocoding_service.dart';
import '../services/instructions.dart';
import '../services/location_service.dart';
import '../services/navigation_engine.dart';
import '../services/routing_service.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';
import '../widgets/maneuver_icon.dart';
import '../widgets/user_marker.dart';

const _routeBlue = Color(0xFF1A73E8);
const _altGrey = Color(0xFF9AA0A6);
const _navGreen = Color(0xFF0B8043);

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _location = LocationService();
  final _geocoder = GeocodingService();
  final _router = RoutingService();
  final _storage = StorageService();
  final _voice = VoiceService();

  // Standort
  StreamSubscription<Position>? _posSub;
  LatLng? _me;
  double? _heading;
  double _speed = 0;
  double _accuracy = 20;
  LocationAccess? _access;
  bool _follow = true;
  bool _mapReady = false;
  double _mapRotation = 0;

  // Suche
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  List<Place> _results = [];
  List<Place> _recent = [];
  Place? _home;
  Place? _work;
  bool _searching = false;
  String? _searchError;
  int _searchSeq = 0;

  // Ziel & Route
  Place? _dest;
  TravelMode _mode = TravelMode.car;
  List<RouteResult> _routes = [];
  int _selected = 0;
  bool _routing = false;
  String? _routeError;
  bool _showSteps = false;

  // Navigation
  NavigationEngine? _engine;
  NavState? _nav;
  bool _rerouting = false;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  bool _voiceOn = true;
  DateTime? _arrivedAt;

  // Simulation (zum Ausprobieren ohne zu fahren)
  Timer? _simTimer;
  double _simAlong = 0;

  bool get _navigating => _engine != null;
  RouteResult? get _route => _routes.isEmpty ? null : _routes[_selected];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {}));
    _loadStored();
    _startLocation();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _simTimer?.cancel();
    _debounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _voice.stop();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _loadStored() async {
    final recent = await _storage.recent();
    final home = await _storage.home();
    final work = await _storage.work();
    final mode = await _storage.travelMode();
    final voice = await _storage.voiceOn();
    if (!mounted) return;
    setState(() {
      _recent = recent;
      _home = home;
      _work = work;
      _mode = mode;
      _voiceOn = voice;
      _voice.enabled = voice;
    });
  }

  // ───────────────────────── Standort ─────────────────────────

  Future<void> _startLocation() async {
    LocationAccess access;
    try {
      access = await _location.ensureAccess();
    } catch (_) {
      access = LocationAccess.denied;
    }
    if (!mounted) return;
    setState(() => _access = access);
    if (access != LocationAccess.granted) return;

    final last = await _location.lastKnown();
    if (last != null && _me == null) _onPosition(last);
    _subscribePositions();
  }

  void _subscribePositions() {
    _posSub?.cancel();
    _posSub = _location.positions(navigating: _navigating).listen(
      (p) {
        if (_simTimer != null) return; // Simulation hat Vorrang
        _onPosition(p);
      },
      onError: (_) {},
    );
  }

  void _onPosition(Position p) {
    _applyPosition(
      LatLng(p.latitude, p.longitude),
      heading: (p.speed > 1.0 && p.heading >= 0) ? p.heading : null,
      speed: math.max(0, p.speed),
      accuracy: p.accuracy,
    );
  }

  void _applyPosition(LatLng pos, {double? heading, double speed = 0, double accuracy = 10}) {
    final first = _me == null;
    _me = pos;
    _speed = speed;
    _accuracy = accuracy;
    if (heading != null) _heading = heading;

    if (_engine != null) {
      final st = _engine!.update(pos, accuracy: accuracy, speed: speed);
      _nav = st;
      // Ohne GPS-Kurs (Stillstand) die Richtung der Route nehmen.
      if (heading == null && !st.offRoute) _heading = st.routeBearing;
      if (st.arrived && _arrivedAt == null) _arrivedAt = DateTime.now();
      if (_engine!.needsReroute) _reroute();
    }

    if (mounted) setState(() {});
    if (!_mapReady) return;
    if (first && !_navigating) {
      _map.move(pos, 16);
    } else if (_follow) {
      _moveCamera();
    }
  }

  void _moveCamera() {
    final me = _me;
    if (me == null || !_mapReady) return;
    if (_navigating) {
      final zoom = _navZoom();
      final bearing = _heading ?? 0;
      // Eigene Position ins untere Drittel setzen: Kartenmitte etwas voraus.
      final size = MediaQuery.of(context).size;
      final mpp = 156543.03392 * math.cos(me.latitude * math.pi / 180) / math.pow(2, zoom);
      final ahead = size.height * 0.22 * mpp;
      final center = const Distance().offset(me, ahead, bearing);
      _map.moveAndRotate(center, zoom, -bearing);
    } else {
      _map.move(me, math.max(_map.camera.zoom, 15));
    }
  }

  double _navZoom() {
    final mode = _engine?.route.mode ?? _mode;
    if (mode == TravelMode.foot) return 18;
    if (mode == TravelMode.bike) return 17.5;
    final kmh = _speed * 3.6;
    if (kmh > 100) return 15;
    if (kmh > 60) return 16;
    return 17;
  }

  void _recenter() {
    setState(() => _follow = true);
    if (_me == null) {
      _startLocation();
      return;
    }
    _moveCamera();
  }

  // ───────────────────────── Suche ─────────────────────────

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() {
        _results = [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 450), () => _runSearch(text));
  }

  Future<void> _runSearch(String text) async {
    final seq = ++_searchSeq;
    try {
      final near = _me ?? (_mapReady ? _map.camera.center : null);
      final res = await _geocoder.search(text, near: near);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = res;
        _searching = false;
        _searchError = res.isEmpty ? 'Nichts gefunden' : null;
      });
    } catch (_) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searching = false;
        _searchError = 'Suche nicht möglich. Internetverbindung prüfen.';
      });
    }
  }

  void _clearSearch() {
    _searchCtrl.clear();
    _searchFocus.unfocus();
    setState(() {
      _results = [];
      _searchError = null;
    });
  }

  Future<void> _selectPlace(Place p) async {
    _searchFocus.unfocus();
    _searchCtrl.text = p.name;
    setState(() {
      _dest = p;
      _results = [];
      _routes = [];
      _routeError = null;
      _showSteps = false;
      _follow = false;
    });
    await _storage.addRecent(p);
    _recent = await _storage.recent();
    if (_mapReady) _map.move(p.location, math.max(_map.camera.zoom, 15));
    _calculateRoute();
  }

  Future<void> _onLongPress(TapPosition _, LatLng point) async {
    if (_navigating) return;
    setState(() {
      _dest = Place(name: 'Wird gesucht …', subtitle: '', location: point);
      _routes = [];
      _follow = false;
    });
    final place = await _geocoder.reverse(point);
    if (!mounted) return;
    _searchCtrl.text = place.name;
    setState(() => _dest = place);
    _calculateRoute();
  }

  void _closeDestination() {
    _clearSearch();
    setState(() {
      _dest = null;
      _routes = [];
      _routeError = null;
    });
  }

  // ───────────────────────── Route ─────────────────────────

  Future<void> _calculateRoute({bool fit = true}) async {
    final dest = _dest;
    if (dest == null) return;
    final from = _me;
    if (from == null) {
      setState(() => _routeError = _access == LocationAccess.granted
          ? 'Warte auf GPS-Position …'
          : 'Standort nicht verfügbar. Bitte Standortzugriff erlauben.');
      return;
    }
    setState(() {
      _routing = true;
      _routeError = null;
    });
    try {
      final routes = await _router.route(from, dest.location, mode: _mode);
      if (!mounted || _dest != dest) return;
      setState(() {
        _routes = routes;
        _selected = 0;
        _routing = false;
      });
      if (fit) _fitRoute();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _routing = false;
        _routeError = e.toString();
      });
    }
  }

  void _fitRoute() {
    final r = _route;
    if (r == null || !_mapReady) return;
    _map.rotate(0);
    _map.fitCamera(CameraFit.coordinates(
      coordinates: r.points,
      padding: const EdgeInsets.fromLTRB(40, 140, 40, 320),
    ));
  }

  void _setMode(TravelMode m) {
    if (m == _mode) return;
    setState(() => _mode = m);
    _storage.setTravelMode(m);
    _calculateRoute();
  }

  // ───────────────────────── Navigation ─────────────────────────

  Future<void> _startNavigation({bool simulate = false}) async {
    final r = _route;
    if (r == null) return;
    _arrivedAt = null;
    _engine = NavigationEngine(r, onAnnounce: (t) => _voice.say(t));
    _follow = true;
    _showSteps = false;
    WakelockPlus.enable();
    if (_me != null) _applyPosition(_me!, heading: _heading, speed: _speed, accuracy: _accuracy);
    if (simulate) {
      _startSimulation();
    } else {
      _subscribePositions(); // mit Navigationsgenauigkeit
    }
    setState(() {});
  }

  void _stopNavigation() {
    _simTimer?.cancel();
    _simTimer = null;
    _engine = null;
    _nav = null;
    _rerouting = false;
    _voice.stop();
    WakelockPlus.disable();
    _subscribePositions();
    if (_mapReady) _map.rotate(0);
    setState(() {
      _dest = null;
      _routes = [];
      _heading = null;
    });
    _clearSearch();
    if (_me != null && _mapReady) _map.move(_me!, 16);
  }

  Future<void> _reroute() async {
    if (_rerouting || _dest == null || _me == null) return;
    if (DateTime.now().difference(_lastReroute) < const Duration(seconds: 8)) return;
    _rerouting = true;
    _lastReroute = DateTime.now();
    setState(() {});
    _voice.say('Route wird neu berechnet');
    try {
      final routes = await _router.route(_me!, _dest!.location,
          mode: _engine!.route.mode, alternatives: false, startBearing: _heading);
      if (!mounted || _engine == null) return;
      _routes = routes;
      _selected = 0;
      _engine!.replaceRoute(routes.first);
      _nav = _engine!.update(_me!, accuracy: _accuracy, speed: _speed);
    } catch (_) {
      _engine?.resetOffRoute();
    } finally {
      _rerouting = false;
      if (mounted) setState(() {});
    }
  }

  void _startSimulation() {
    _simTimer?.cancel();
    _simAlong = 0;
    _simTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final r = _engine?.route;
      if (r == null) return;
      final speed = switch (r.mode) {
        TravelMode.car => 14.0, // ca. 50 km/h
        TravelMode.bike => 5.0,
        TravelMode.foot => 1.5,
      };
      _simAlong = math.min(r.lineLength, _simAlong + speed * 0.5);
      final p = pointAlong(r.points, r.cumulative, _simAlong);
      final ahead = pointAlong(r.points, r.cumulative, math.min(r.lineLength, _simAlong + 10));
      _applyPosition(p,
          heading: p == ahead ? _heading : bearingDegrees(p, ahead), speed: speed, accuracy: 5);
      if (_simAlong >= r.lineLength) {
        _simTimer?.cancel();
        _simTimer = null;
      }
    });
  }

  void _toggleVoice() {
    setState(() {
      _voiceOn = !_voiceOn;
      _voice.enabled = _voiceOn;
    });
    if (!_voiceOn) _voice.stop();
    _storage.setVoiceOn(_voiceOn);
  }

  // ───────────────────────── Favoriten ─────────────────────────

  Future<void> _saveFavorite(bool home) async {
    final d = _dest;
    if (d == null) return;
    if (home) {
      await _storage.setHome(d);
    } else {
      await _storage.setWork(d);
    }
    await _loadStored();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(home ? 'Als Zuhause gespeichert' : 'Als Arbeit gespeichert')),
    );
  }

  // ───────────────────────── UI ─────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          _buildMap(),
          if (_navigating) ..._buildNavigationUi(context) else ..._buildBrowseUi(context),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final r = _route;
    final polylines = <Polyline>[];
    if (!_navigating) {
      for (var i = 0; i < _routes.length; i++) {
        if (i == _selected) continue;
        polylines.add(Polyline(
          points: _routes[i].points,
          strokeWidth: 6,
          color: _altGrey,
          borderStrokeWidth: 2,
          borderColor: Colors.white,
        ));
      }
    }
    if (r != null) {
      polylines.add(Polyline(
        points: r.points,
        strokeWidth: 7,
        color: _routeBlue,
        borderStrokeWidth: 2.5,
        borderColor: const Color(0xFF0D47A1),
      ));
    }

    final me = _navigating && _nav != null && !_nav!.offRoute ? _nav!.snappedPosition : _me;

    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: const LatLng(51.1657, 10.4515), // Mitte Deutschlands
        initialZoom: 6,
        maxZoom: 19,
        minZoom: 3,
        onMapReady: () {
          _mapReady = true;
          if (_me != null) _map.move(_me!, 16);
        },
        onLongPress: _onLongPress,
        onTap: (_, _) => _searchFocus.unfocus(),
        onPositionChanged: (camera, hasGesture) {
          if (camera.rotation != _mapRotation) setState(() => _mapRotation = camera.rotation);
          if (hasGesture && _follow) setState(() => _follow = false);
        },
      ),
      children: [
        TileLayer(
          urlTemplate: ApiConfig.tileUrl,
          userAgentPackageName: ApiConfig.packageName,
          maxNativeZoom: 19,
        ),
        PolylineLayer(polylines: polylines),
        MarkerLayer(markers: [
          if (_dest != null && !(_nav?.arrived ?? false))
            Marker(
              point: _dest!.location,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              rotate: true,
              child: const Icon(Icons.location_on, color: Color(0xFFEA4335), size: 44),
            ),
          if (me != null)
            Marker(
              point: me,
              width: _heading != null ? 34 : 22,
              height: _heading != null ? 34 : 22,
              child: UserMarker(heading: _heading, navigating: _navigating),
            ),
        ]),
        ExpandableAttributionLayer(
          alignment: Alignment.bottomLeft,
          expandedBuilder: (_) => const Text(
            '© OpenStreetMap-Mitwirkende · Routing: OSRM/FOSSGIS · Suche: Photon/Nominatim',
            style: TextStyle(fontSize: 11),
          ),
        ),
      ],
    );
  }

  // ───── Kartenansicht (ohne Navigation)

  List<Widget> _buildBrowseUi(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final showList = _searchFocus.hasFocus || _results.isNotEmpty || _searchError != null;
    return [
      Positioned(
        top: top + 10,
        left: 12,
        right: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _searchBar(),
            if (showList && _dest == null) _searchList(),
            if (_access != null && _access != LocationAccess.granted) _locationHint(),
          ],
        ),
      ),
      Positioned(
        right: 12,
        bottom: _dest != null ? 300 : 32,
        child: Column(
          children: [
            if (_mapRotation.abs() > 0.5)
              _roundButton(
                icon: Icons.explore,
                tooltip: 'Nach Norden ausrichten',
                onTap: () => _map.rotate(0),
              ),
            const SizedBox(height: 10),
            _roundButton(
              icon: _follow ? Icons.my_location : Icons.location_searching,
              tooltip: 'Mein Standort',
              onTap: _recenter,
              color: _follow ? _routeBlue : Colors.black87,
            ),
          ],
        ),
      ),
      if (_dest != null)
        Positioned(left: 0, right: 0, bottom: 0, child: _destinationSheet(context)),
    ];
  }

  Widget _searchBar() {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(28),
      color: Colors.white,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(_dest != null ? Icons.place : Icons.search, color: Colors.black54),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Hier suchen',
                border: InputBorder.none,
              ),
              onTap: () {
                if (_dest != null) {
                  setState(() {
                    _dest = null;
                    _routes = [];
                  });
                  _onSearchChanged(_searchCtrl.text);
                }
              },
              onChanged: _onSearchChanged,
              onSubmitted: (t) {
                _debounce?.cancel();
                if (_results.isNotEmpty) {
                  _selectPlace(_results.first);
                } else {
                  _runSearch(t);
                }
              },
            ),
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          if (_searchCtrl.text.isNotEmpty || _dest != null)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Löschen',
              onPressed: _dest != null ? _closeDestination : _clearSearch,
            ),
        ],
      ),
    );
  }

  Widget _searchList() {
    final query = _searchCtrl.text.trim();
    final items = <Widget>[];
    if (query.length < 2) {
      if (_home != null) {
        items.add(_placeTile(_home!, icon: Icons.home, title: 'Zuhause'));
      }
      if (_work != null) {
        items.add(_placeTile(_work!, icon: Icons.work, title: 'Arbeit'));
      }
      for (final p in _recent) {
        items.add(_placeTile(p, icon: Icons.history));
      }
      if (items.isEmpty) {
        items.add(const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('Adresse, Ort oder Geschäft eingeben'),
          subtitle: Text('Tipp: Lange auf die Karte drücken setzt ein Ziel.'),
        ));
      }
    } else if (_searchError != null && _results.isEmpty) {
      items.add(ListTile(leading: const Icon(Icons.search_off), title: Text(_searchError!)));
    } else {
      for (final p in _results) {
        final d = _me == null ? null : distanceMeters(_me!, p.location);
        items.add(_placeTile(p, icon: Icons.place, trailing: d == null ? null : formatDistance(d)));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: items),
      ),
    );
  }

  Widget _placeTile(Place p, {required IconData icon, String? title, String? trailing}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE8EAED),
        child: Icon(icon, color: Colors.black54, size: 20),
      ),
      title: Text(title ?? p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(title != null ? p.name : p.subtitle,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing == null
          ? null
          : Text(trailing, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      onTap: () => _selectPlace(p),
    );
  }

  Widget _locationHint() {
    final (text, action, onTap) = switch (_access!) {
      LocationAccess.serviceOff => (
          'Standortdienste sind ausgeschaltet.',
          'Einschalten',
          () async {
            await _location.openSettings();
            _startLocation();
          }
        ),
      LocationAccess.deniedForever => (
          'Standortzugriff wurde verweigert.',
          'Einstellungen',
          () async {
            await _location.openAppSettings();
          }
        ),
      _ => ('Die App braucht deinen Standort für die Navigation.', 'Erlauben', _startLocation),
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFFFFF4E5),
        child: ListTile(
          leading: const Icon(Icons.location_off, color: Colors.orange),
          title: Text(text),
          trailing: TextButton(onPressed: onTap, child: Text(action)),
        ),
      ),
    );
  }

  Widget _destinationSheet(BuildContext context) {
    final dest = _dest!;
    final r = _route;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Material(
      elevation: 12,
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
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
                            style: const TextStyle(color: Colors.black54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (v) {
                    if (v == 'home') _saveFavorite(true);
                    if (v == 'work') _saveFavorite(false);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'home', child: Text('Als Zuhause speichern')),
                    PopupMenuItem(value: 'work', child: Text('Als Arbeit speichern')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<TravelMode>(
              segments: const [
                ButtonSegment(value: TravelMode.car, icon: Icon(Icons.directions_car), label: Text('Auto')),
                ButtonSegment(value: TravelMode.bike, icon: Icon(Icons.directions_bike), label: Text('Rad')),
                ButtonSegment(value: TravelMode.foot, icon: Icon(Icons.directions_walk), label: Text('Fuß')),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _setMode(s.first),
            ),
            const SizedBox(height: 10),
            if (_routing)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_routeError != null)
              ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: Text(_routeError!),
                trailing: TextButton(onPressed: _calculateRoute, child: const Text('Erneut')),
              )
            else if (r != null) ...[
              if (_routes.length > 1)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _routes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => ChoiceChip(
                      label: Text('${formatDuration(_routes[i].duration)} · '
                          '${formatDistance(_routes[i].distance)}'),
                      selected: i == _selected,
                      onSelected: (_) {
                        setState(() => _selected = i);
                        _fitRoute();
                      },
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(formatDuration(r.duration),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w700, color: _navGreen)),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '(${formatDistance(r.distance)}) · Ankunft '
                      '${formatClock(DateTime.now().add(Duration(seconds: r.duration.round())))}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _routeBlue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () => _startNavigation(),
                      icon: const Icon(Icons.navigation),
                      label: const Text('Starten', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12)),
                    onPressed: () => setState(() => _showSteps = !_showSteps),
                    icon: Icon(_showSteps ? Icons.map : Icons.list),
                    label: Text(_showSteps ? 'Karte' : 'Schritte'),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Fahrt simulieren',
                    onPressed: () => _startNavigation(simulate: true),
                    icon: const Icon(Icons.play_circle_outline),
                  ),
                ],
              ),
              if (_showSteps) _stepsList(r),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stepsList(RouteResult r) {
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
            onTap: () {
              if (_mapReady) _map.move(s.maneuver.location, 17);
            },
          );
        },
      ),
    );
  }

  // ───── Navigationsansicht

  List<Widget> _buildNavigationUi(BuildContext context) {
    final nav = _nav;
    final pad = MediaQuery.of(context).padding;
    final mode = _engine!.route.mode;
    return [
      Positioned(
        top: pad.top + 8,
        left: 10,
        right: 10,
        child: _maneuverBanner(nav, mode),
      ),
      Positioned(
        left: 12,
        bottom: 120 + pad.bottom,
        child: _speedBadge(),
      ),
      Positioned(
        right: 12,
        bottom: 120 + pad.bottom,
        child: Column(
          children: [
            _roundButton(
              icon: _voiceOn ? Icons.volume_up : Icons.volume_off,
              tooltip: _voiceOn ? 'Ton aus' : 'Ton an',
              onTap: _toggleVoice,
            ),
            const SizedBox(height: 10),
            _roundButton(
              icon: Icons.alt_route,
              tooltip: 'Übersicht',
              onTap: () {
                setState(() => _follow = false);
                _fitRoute();
              },
            ),
          ],
        ),
      ),
      if (!_follow)
        Positioned(
          left: 0,
          right: 0,
          bottom: 120 + pad.bottom,
          child: Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _routeBlue),
              onPressed: _recenter,
              icon: const Icon(Icons.navigation),
              label: const Text('Zentrieren'),
            ),
          ),
        ),
      Positioned(left: 0, right: 0, bottom: 0, child: _navBottomBar(nav, pad.bottom)),
    ];
  }

  Widget _maneuverBanner(NavState? nav, TravelMode mode) {
    if (nav == null) {
      return _bannerShell(
        child: const Row(children: [
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
          SizedBox(width: 16),
          Text('Warte auf GPS …', style: TextStyle(color: Colors.white, fontSize: 20)),
        ]),
      );
    }
    if (nav.arrived) {
      return _bannerShell(
        child: Row(children: [
          const Icon(Icons.flag, color: Colors.white, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Text('Ziel erreicht\n${_dest?.name ?? ''}',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
    }
    if (_rerouting || nav.offRoute) {
      return _bannerShell(
        color: const Color(0xFF5F6368),
        child: const Row(children: [
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
          SizedBox(width: 16),
          Text('Route wird neu berechnet …', style: TextStyle(color: Colors.white, fontSize: 18)),
        ]),
      );
    }
    final step = nav.nextStep;
    final after = nav.stepAfter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bannerShell(
          child: Row(
            children: [
              Column(
                children: [
                  Icon(step == null ? Icons.straight : maneuverIcon(step.maneuver),
                      color: Colors.white, size: 48),
                  Text(formatDistance(nav.distanceToNext),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  step == null ? 'Der Route folgen' : instructionFor(step, mode: mode),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (after != null && step != null && (after.alongRoute - step.alongRoute) < 300)
          Container(
            margin: const EdgeInsets.only(top: 2, left: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF0A6B38),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Dann ', style: TextStyle(color: Colors.white, fontSize: 15)),
              Icon(maneuverIcon(after.maneuver), color: Colors.white, size: 20),
            ]),
          ),
      ],
    );
  }

  Widget _bannerShell({required Widget child, Color color = _navGreen}) {
    return Material(
      elevation: 6,
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );
  }

  Widget _speedBadge() {
    final kmh = (_speed * 3.6).round();
    return Material(
      elevation: 4,
      shape: const CircleBorder(),
      color: Colors.white,
      child: SizedBox(
        width: 64,
        height: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$kmh', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const Text('km/h', style: TextStyle(fontSize: 11, color: Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _navBottomBar(NavState? nav, double bottomPad) {
    final remaining = nav?.remainingDistance ?? _engine!.route.distance;
    final seconds = nav?.remainingDuration ?? _engine!.route.duration;
    final eta = DateTime.now().add(Duration(seconds: seconds.round()));
    return Material(
      elevation: 12,
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 12, 14 + bottomPad),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatDuration(seconds),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w700, color: _navGreen)),
                  Text('${formatDistance(remaining)} · Ankunft ${formatClock(eta)}',
                      style: const TextStyle(fontSize: 15, color: Colors.black54)),
                ],
              ),
            ),
            if (_simTimer != null)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(label: Text('Simulation')),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD93025),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
              onPressed: _stopNavigation,
              child: const Text('Beenden', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color color = Colors.black87,
  }) {
    return Material(
      elevation: 4,
      shape: const CircleBorder(),
      color: Colors.white,
      child: IconButton(
        icon: Icon(icon, color: color),
        tooltip: tooltip,
        onPressed: onTap,
        iconSize: 26,
        padding: const EdgeInsets.all(12),
      ),
    );
  }
}
