import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../logic/game/road_sign.dart';
import '../logic/navi_controller.dart';
import '../services/format.dart';
import '../texts_game.dart';
import 'app_theme.dart';
import 'sign_icon.dart';

/// Room of the limit sign with the board of hours under it: the signs of the
/// game stand below, so the limit never moves when one comes or goes (Susi).
const limitRoom = 90.0;

const _signSize = 48.0;
const _badgeSize = 24.0;
const _gap = 8.0;

/// The most the distance under a sign grows with the large text setting.
const _maxTextScale = 4 / 3;

double _distanceHeight(TextScaler scaler) =>
    (math.min(scaler.scale(12), 12 * _maxTextScale) * 1.25).ceilToDouble();

/// Height of one place for a sign: gap, sign and the distance under it.
double signSlotHeight(TextScaler scaler) => _gap + _signSize + _distanceHeight(scaler);

/// How many signs fit with the limit into [room] dp: two at most.
int signSlots(double room, TextScaler scaler) =>
    ((room - limitRoom) / signSlotHeight(scaler)).floor().clamp(0, 2);

/// The column at the right edge: the speed limit, below it the signs of the
/// game that are coming up, nearest first. It is not operated.
class SignColumn extends StatelessWidget {
  final NaviController controller;
  final Widget limit;

  /// Places for signs that fit on this screen.
  final int slots;

  /// Standing on something below (portrait): the empty places are kept, so
  /// the limit stays where it is.
  final bool keepRoom;

  const SignColumn({
    super.key,
    required this.controller,
    required this.limit,
    required this.slots,
    this.keepRoom = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final me = c.me;
    final places = c.game.on ? slots : 0;
    final spots = me == null || places == 0
        ? const <SignSpot>[]
        : c.game.spotsNear(me, c.heading, inTown: c.limits.inTown).take(places).toList();
    final height = signSlotHeight(MediaQuery.textScalerOf(context));
    return SizedBox(
      width: 72,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: limitRoom),
          child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: limit),
        ),
        for (var i = 0; i < (keepRoom ? places : spots.length); i++)
          IgnorePointer(
            child: SizedBox(
              height: height,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                reverseDuration: const Duration(milliseconds: 300),
                child: i < spots.length
                    ? _Spot(key: ValueKey(spots[i].signs.first.id), spot: spots[i])
                    : const SizedBox.shrink(),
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

  const _Spot({super.key, required this.spot});

  String get _label {
    final names = spot.signs.map((s) => s.kind.semantics).join(' und ');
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
        const SizedBox(height: _gap),
        SizedBox.square(
          dimension: _signSize,
          child: Stack(clipBehavior: Clip.none, children: [
            SignIcon(kind: spot.signs.first.kind, size: _signSize),
            if (spot.signs.length > 1)
              Positioned(
                  right: -6,
                  bottom: -4,
                  child: SignIcon(kind: spot.signs[1].kind, size: _badgeSize)),
          ]),
        ),
        if (!spot.behind) _distance(context),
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
