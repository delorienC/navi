import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/game/road_sign.dart';
import '../logic/navi_controller.dart';
import '../services/format.dart';
import '../texts_game.dart';
import '../texts_length.dart';
import 'app_theme.dart';
import 'sign_icon.dart';
import 'time_board.dart';

/// Every sign of the list has the same size, the speed limit too: the large
/// one where the limit and all places below it fit, else the small one. It
/// depends on the screen alone, so it never changes during a drive.
double listSignSizeFor(Size screen, EdgeInsets pad, TextScaler scaler) {
  final fits = screen.width > screen.height
      ? screen.height - pad.vertical - 40 >=
          limitRoom(_largeSign) + maxSlotsLandscape * signSlotHeight(scaler, _largeSign)
      // Portrait: banner above and speedometer below leave the room for two.
      : screen.height >= 800;
  return fits ? _largeSign : _smallSign;
}

const _largeSign = 56.0, _smallSign = 48.0;

/// Room of the limit sign with the board of hours under it: the signs of the
/// game stand below, so the limit never moves when one comes or goes (Susi).
double limitRoom(double size) => size + 2 + restBoardHeight + slotGap;

/// Most signs below the limit: above the speedometer, and beside the map.
const maxSlotsPortrait = 2, maxSlotsLandscape = 3;

/// Keys of the places a new sign flies to: the limit at the top and the first
/// free place below it.
const limitSlotKey = ValueKey('sign-slot-limit');
const freeSlotKey = ValueKey('sign-slot-free');

/// Gap above a sign in its place.
const slotGap = 4.0;

const _badgeSize = 24.0;

/// The most the distance under a sign grows with the large text setting.
const _maxTextScale = 4 / 3;

double _distanceHeight(TextScaler scaler) =>
    math.max(listBoardHeight, (math.min(scaler.scale(12), 12 * _maxTextScale) * 1.25).ceilToDouble());

/// Height of one place for a sign: gap, sign and the distance under it.
double signSlotHeight(TextScaler scaler, double size) => slotGap + size + _distanceHeight(scaler);

/// What the limit takes more when it has a length and hours: a second board.
const secondBoardRoom = listBoardHeight + 4;

/// How many signs fit with the limit into [room] dp, at most [max].
int signSlots(double room, TextScaler scaler, double size, int max, {bool twoBoards = false}) =>
    ((room - limitRoom(size) - (twoBoards ? secondBoardRoom : 0)) / signSlotHeight(scaler, size))
        .floor()
        .clamp(0, max);

/// The list of signs: the speed limit at the top, below it the signs of the
/// game that are coming up, nearest first. It is not operated.
class SignColumn extends StatelessWidget {
  final NaviController controller;
  final Widget limit;

  /// Places for signs that fit on this screen.
  final int slots;

  /// Diameter of every sign, see [listSignSizeFor].
  final double size;

  const SignColumn(
      {super.key, required this.controller, required this.limit, required this.slots, required this.size});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final me = c.me;
    final places = c.game.on ? slots : 0;
    final spots = me == null || places == 0
        ? const <SignSpot>[]
        : c.game.spotsNear(me, c.heading, inTown: c.limits.inTown, max: places);
    final height = signSlotHeight(MediaQuery.textScalerOf(context), size);
    return SizedBox(
      width: 72,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          key: limitSlotKey,
          constraints: BoxConstraints(minHeight: limitRoom(size)),
          child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: limit),
        ),
        // Without places a new sign still flies to where the list goes on.
        if (places == 0) SizedBox(key: freeSlotKey, width: size),
        for (var i = 0; i < places; i++)
          IgnorePointer(
            child: SizedBox(
              key: i == spots.length ? freeSlotKey : null,
              width: size,
              // A place with a board of what is left is as high as the board.
              height: i < spots.length && spots[i].left != null
                  ? math.max(height, slotGap + size + restBoardHeight)
                  : height,
              child: OverflowBox(
                maxWidth: 72,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  reverseDuration: const Duration(milliseconds: 300),
                  child: i < spots.length
                      ? _Spot(key: ValueKey(spots[i].signs.first.id), spot: spots[i], size: size)
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// One place: the sign, a second one of the same place small on its corner,
/// and how far it is.
class _Spot extends StatelessWidget {
  final SignSpot spot;
  final double size;

  const _Spot({super.key, required this.spot, required this.size});

  String get _label {
    final names = spot.signs.map((s) => s.kind.semantics).join(' und ');
    final left = spot.left;
    if (left != null) return LengthTexts.restSemantics(names, restSpokenMeters(left));
    return spot.behind
        ? GameTexts.signMapBehindSemantics(names)
        : GameTexts.signMapSemantics(names, formatDistance(spot.meters));
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: _label,
      excludeSemantics: true,
      child: Column(children: [
        const SizedBox(height: slotGap),
        SizedBox.square(
          dimension: size,
          child: Stack(clipBehavior: Clip.none, children: [
            SignIcon(kind: spot.signs.first.kind, size: size),
            if (spot.signs.length > 1)
              Positioned(
                  right: -6,
                  bottom: -4,
                  child: SignIcon(kind: spot.signs[1].kind, size: _badgeSize)),
          ]),
        ),
        // A sign that holds now counts down; one ahead shows the way to it.
        if (spot.left case final left?)
          RestBoard(left: left)
        else if (!spot.behind)
          _distance(context),
      ]),
    );
  }

  Widget _distance(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: context.panelColor, borderRadius: BorderRadius.circular(6)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: _maxTextScale,
            child: Text(formatDistance(spot.meters),
                maxLines: 1, style: TextStyle(fontSize: 12, height: 1.25, color: context.textColor)),
          ),
        ),
      );
}

/// Fades [child] out while the menu is open over its place (Susi).
class HiddenUnderMenu extends StatefulWidget {
  final AutoClose menu;
  final Widget child;

  const HiddenUnderMenu({super.key, required this.menu, required this.child});

  @override
  State<HiddenUnderMenu> createState() => _HiddenUnderMenuState();
}

class _HiddenUnderMenuState extends State<HiddenUnderMenu> {
  @override
  void initState() {
    super.initState();
    widget.menu.addListener(_changed);
  }

  @override
  void dispose() {
    widget.menu.removeListener(_changed);
    super.dispose();
  }

  /// The menu also closes while the screen is being built (a window opened
  /// over the map): then this follows after the frame.
  void _changed() {
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: widget.menu.open,
        child: AnimatedOpacity(
            opacity: widget.menu.open ? 0 : 1,
            duration: const Duration(milliseconds: 200),
            child: widget.child),
      );
}

/// Keeps the height the things at the top take, for what has to stay below.
class TopInsetBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, double inset, ValueChanged<double> report) builder;

  const TopInsetBuilder({super.key, required this.builder});

  @override
  State<TopInsetBuilder> createState() => _TopInsetBuilderState();
}

class _TopInsetBuilderState extends State<TopInsetBuilder> {
  double _inset = 0;

  void _report(double inset) {
    if (mounted && inset != _inset) setState(() => _inset = inset);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _inset, _report);
}
