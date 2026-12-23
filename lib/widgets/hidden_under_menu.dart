import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';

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
