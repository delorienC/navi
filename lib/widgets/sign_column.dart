import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/ahead_scan.dart';
import '../logic/game/road_sign.dart';
import '../logic/game/sign_kind.dart';
import '../logic/game/sign_spots.dart';
import '../logic/listed_limit.dart';
import '../logic/navi_controller.dart';
import '../logic/placed_entry.dart';
import '../services/format.dart';
import '../services/geo_math.dart';
import '../services/road_class.dart';
import '../texts_game.dart';
import '../texts_junction.dart';
import '../texts_length.dart';
import '../texts_voice_ahead.dart';
import 'app_theme.dart';
import 'mic_status.dart';
import 'palette.dart';
import 'sign_glow.dart';
import 'sign_icon.dart';
import 'speed_widgets.dart';
import 'time_board.dart';

/// Every sign of the list has the same size, the speed limit too: the large
/// one where the limit and all places below it fit, else the small one. It
/// depends on the screen alone, so it never changes during a drive.
double listSignSizeFor(Size screen, EdgeInsets pad, TextScaler scaler) {
  final fits = screen.width > screen.height
      ? screen.height - pad.vertical - 40 >=
            limitRoom(_largeSign) + maxSlotsLandscape * signSlotHeight(scaler, _largeSign)
      // Portrait: a low row above the map.
      : false;
  return fits ? _largeSign : _smallSign;
}

const _largeSign = 56.0, _smallSign = 48.0;

/// Room of the limit sign with the board of hours under it: the signs of the
/// game stand below, so the limit never moves when one comes or goes.
double limitRoom(double size) => size + 2 + restBoardHeight + slotGap;

/// Most signs below the limit: above the speedometer, and beside the map.
const maxSlotsPortrait = 2, maxSlotsLandscape = 3;

/// Keys of the places a new sign flies to: the limit at the top and the first
/// free place below it.
const limitSlotKey = ValueKey('sign-slot-limit');
const freeSlotKey = ValueKey('sign-slot-free');

/// Gap above a sign in its place.
const slotGap = 4.0;

/// Gap between the limit ahead and its distance.
const limitAheadGap = 4.0;

const _badgeSize = 24.0;

/// The most the distance under a sign grows with the large text setting.
const _maxTextScale = 4 / 3;

double _distanceHeight(TextScaler scaler) =>
    math.max(listBoardHeight, (math.min(scaler.scale(12), 12 * _maxTextScale) * 1.25).ceilToDouble());

/// Height of one place for a sign: gap, sign and the distance under it.
double signSlotHeight(TextScaler scaler, double size) => slotGap + size + _distanceHeight(scaler);

/// What the limit takes more when it has a length and hours: a second board.
const secondBoardRoom = listBoardHeight + 4;

/// Width of a place in the row at the top (portrait).
const rowSlotWidth = 60.0;

/// Upright, the list is a row under the buttons at the top: how many
/// signs stand beside the limit with [room] dp left down to the speedometer.
int rowSlots(double room) => room < 100 ? 0 : (room < 140 ? 1 : maxSlotsPortrait);

/// Room (dp) in which the row and a long message below it fit.
const roomForMessages = 230.0;

/// How many signs fit with the limit into [room] dp, at most [max].
int signSlots(double room, TextScaler scaler, double size, int max, {bool twoBoards = false}) =>
    ((room - limitRoom(size) - (twoBoards ? secondBoardRoom : 0)) / signSlotHeight(scaler, size)).floor().clamp(0, max);

/// The signs of the game in the list when it has [places] for them.
List<SignSpot> _listedSpots(NaviController c, int places) {
  final me = c.me;
  if (me == null || places <= 0) return const [];
  return c.game.spotsNear(
    me,
    c.heading,
    inTown: c.limits.inTown,
    max: places,
    before: c.limits.roadClass == RoadClass.motorway ? showBeforeOnMotorway : null,
    onWay: c.way.ahead,
  );
}

/// The sign of the hint "Einmündung voraus" stands here (whole or as the small one).
bool _isJunctionAhead(NaviController c, SignSpot spot) {
  final key = c.ahead.junctionHint?.spot.key;
  return key != null && spot.signs.take(2).any((s) => AheadScan.junctionKey(s) == key);
}

/// True if the list with [slots] places shows the sign of the hint
/// "Einmündung voraus": then it glows there and no strip says it again.
bool junctionInList(NaviController c, int slots) =>
    _listedSpots(c, slots - (slots > 0 && c.ahead.listed != null ? 1 : 0)).any((s) => _isJunctionAhead(c, s));

/// The list of signs: the speed limit at the top, below it the signs of the
/// game that are coming up, nearest first. It is not operated.
class SignColumn extends StatefulWidget {
  final NaviController controller;
  final MapLimitSign limit;

  /// How long an entry said with "minus" is shown behind the car.
  static const placedFor = Duration(seconds: 8);

  /// Places for signs that fit on this screen.
  final int slots;

  /// Diameter of every sign, see [listSignSizeFor].
  final double size;

  /// Side by side instead of one below the other.
  final bool row;

  /// Little room below the row: while the microphone shows a message only the
  /// limit stays, the message takes the place of the others.
  final bool tight;

  const SignColumn({
    super.key,
    this.row = false,
    this.tight = false,
    required this.controller,
    required this.limit,
    required this.slots,
    required this.size,
  });

  @override
  State<SignColumn> createState() => _SignColumnState();
}

class _SignColumnState extends State<SignColumn> {
  int _seen = 0; // the last entry put behind the car
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The entry put behind the car, for [SignColumn.placedFor] after it came.
  PlacedEntry? get _placed {
    final entry = widget.controller.mic.placed;
    if (entry == null) return null;
    if (entry.id != _seen) {
      _seen = entry.id;
      _timer?.cancel();
      _timer = Timer(SignColumn.placedFor, () {
        if (mounted) setState(() {});
      });
    }
    return _timer!.isActive ? entry : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controller.mic, widget.controller]),
    builder: (context, _) => _list(context),
  );

  Widget _list(BuildContext context) {
    final c = widget.controller;
    final size = widget.size;
    final slots = widget.tight && MicPills.shown(c.mic) ? 0 : widget.slots;
    final me = c.me;
    final placed = _placed;
    // In steps of 10 m, growing while the car drives on.
    final behind = placed == null ? 0 : ((me == null ? placed.meters : placed.behind(me)) / 10).round() * 10;
    // The limit ahead is the first place below the limit, also with the game off.
    final ahead = slots > 0 ? c.ahead.listed : null;
    final off = ahead == null ? 0 : 1;
    final places = c.game.on ? slots : off;
    var spots = _listedSpots(c, places - off);
    // Signs just put behind the car stand in the first free place, the lowest
    // one if all are taken, and not a second time among the others.
    final put = placed != null && placed.kinds.isNotEmpty && places - off > 0 ? placed : null;
    if (put != null) {
      spots = [
        for (final s in spots)
          if (!s.signs.any((sign) => put.kinds.contains(sign.kind) && _near(sign.at, put.at))) s,
      ].take(places - off - 1).toList();
    }
    final count = off + spots.length + (put == null ? 0 : 1);
    final height = signSlotHeight(MediaQuery.textScalerOf(context), size);
    final row = widget.row;
    return SizedBox(
      width: row ? null : 72,
      child: Flex(
        direction: row ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: row ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Container(
            key: limitSlotKey,
            width: row ? rowSlotWidth : null,
            padding: EdgeInsets.only(top: row ? slotGap : 0),
            constraints: BoxConstraints(minHeight: limitRoom(size)),
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: placed != null && placed.kinds.isEmpty ? widget.limit.putBehind(behind) : widget.limit,
            ),
          ),
          // Without places a new sign still flies to where the list goes on.
          if (places == 0) SizedBox(key: freeSlotKey, width: row ? 0 : size),
          for (var i = 0; i < places; i++)
            IgnorePointer(
              child: SizedBox(
                key: i == count ? freeSlotKey : null,
                width: row ? rowSlotWidth : size,
                // A place with a board is as high as the board.
                height: i < off
                    ? height + limitAheadGap
                    : (i - off < spots.length && spots[i - off].left != null) ||
                          (put != null && i - off == spots.length)
                    ? math.max(height, slotGap + size + restBoardHeight)
                    : height,
                // A leaving sign with a board may be higher than its place gets.
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  maxWidth: 72,
                  minHeight: 0,
                  maxHeight: slotGap + size + 2 * restBoardHeight,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    reverseDuration: const Duration(milliseconds: 200),
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                    child: i < off
                        ? _LimitAhead(key: ValueKey('ahead${ahead!.kmh}'), limit: ahead, size: size)
                        : i - off < spots.length
                        ? _Spot(
                            key: ValueKey(spots[i - off].signs.first.id),
                            spot: spots[i - off],
                            size: size,
                            glows: _isJunctionAhead(c, spots[i - off]),
                          )
                        : put != null && i - off == spots.length
                        ? _Put(key: ValueKey('put${put.id}'), entry: put, behind: behind, size: size)
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

bool _near(LatLng a, LatLng b) => distanceMeters(a, b) <= 30;

/// The sign, a second one of the same place small on its corner.
Widget _signs(List<SignKind> kinds, double size) => SizedBox.square(
  dimension: size,
  child: Stack(
    clipBehavior: Clip.none,
    children: [
      SignIcon(kind: kinds.first, size: size),
      if (kinds.length > 1)
        Positioned(
          right: -6,
          bottom: -4,
          child: SignIcon(kind: kinds[1], size: _badgeSize),
        ),
    ],
  ),
);

/// The limit ahead: its sign and how far it is, counting down. The distance
/// is amber when the car is too fast to come to the sign in time.
class _LimitAhead extends StatelessWidget {
  final ListedLimit limit;
  final double size;

  const _LimitAhead({super.key, required this.limit, required this.size});

  @override
  Widget build(BuildContext context) {
    final meters = ((limit.left / 10).round() * 10).clamp(10, 100000);
    final distance = formatDistance(meters.toDouble());
    return Semantics(
      container: true,
      label: AheadVoiceTexts.listSemantics(LengthTexts.limitName(limit.kmh), AheadVoiceTexts.spokenDistance(meters)),
      excludeSemantics: true,
      child: Column(
        children: [
          const SizedBox(height: slotGap),
          SpeedLimitSign(kmh: limit.kmh, size: size, own: limit.own),
          const SizedBox(height: limitAheadGap), // the shadow ring of the sign stays free
          DecoratedBox(
            decoration: BoxDecoration(
              color: limit.tooFast ? warnAmber : context.panelColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: _maxTextScale,
                child: Text(
                  AheadVoiceTexts.listDistance(distance),
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, height: 1.25, color: limit.tooFast ? ink : context.textColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The place of signs just put behind the car.
class _Put extends StatelessWidget {
  final PlacedEntry entry;
  final int behind;
  final double size;

  const _Put({super.key, required this.entry, required this.behind, required this.size});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: GameTexts.behindBoardDetail(entry.name, behind),
    excludeSemantics: true,
    child: Column(
      children: [
        const SizedBox(height: slotGap),
        _signs(entry.kinds, size),
        BehindBoard(meters: behind, signSize: size),
      ],
    ),
  );
}

/// One place: the sign, a second one of the same place small on its corner,
/// and how far it is.
class _Spot extends StatelessWidget {
  final SignSpot spot;
  final double size;

  /// "Einmündung voraus": the sign glows amber.
  final bool glows;

  const _Spot({super.key, required this.spot, required this.size, required this.glows});

  String get _label {
    final names = spot.signs.map((s) => s.kind.semantics).join(GameTexts.and);
    final left = spot.left;
    if (left != null) return LengthTexts.restSemantics(names, restSpokenMeters(left));
    return spot.behind
        ? GameTexts.signMapBehindSemantics(names)
        : GameTexts.signMapSemantics(names, formatDistance(spot.meters));
  }

  @override
  Widget build(BuildContext context) {
    final signs = _signs([for (final sign in spot.signs) sign.kind], size);
    return Semantics(
      container: true,
      liveRegion: glows,
      label: glows ? JunctionTexts.semantics((spot.meters / 10).round() * 10) : _label,
      excludeSemantics: true,
      child: Column(
        children: [
          const SizedBox(height: slotGap),
          glows ? SignGlow(size: size, child: signs) : signs,
          // A sign that holds now counts down; one ahead shows the way to it.
          if (spot.left case final left?) RestBoard(left: left) else if (!spot.behind) _distance(context),
        ],
      ),
    );
  }

  Widget _distance(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: glows ? warnAmber : context.panelColor, borderRadius: BorderRadius.circular(6)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: _maxTextScale,
        child: Text(
          formatDistance(spot.meters),
          maxLines: 1,
          style: TextStyle(fontSize: 12, height: 1.25, color: glows ? ink : context.textColor),
        ),
      ),
    ),
  );
}
