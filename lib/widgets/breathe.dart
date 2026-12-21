import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Soft pulsing for the sign that needs a look: opacity [low] to 1 and back,
/// once per second, below the rate that can disturb. With reduced motion it
/// does not move; a calm amber background shows it instead.
class Breathe extends StatefulWidget {
  final bool active;
  final double low;
  final Widget child;

  const Breathe({super.key, required this.active, required this.child, this.low = 0.35});

  @override
  State<Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<Breathe> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(Breathe old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !_still) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    if (_still) {
      return DecoratedBox(
        decoration: const BoxDecoration(shape: BoxShape.circle, color: calmAmber),
        child: widget.child,
      );
    }
    return AnimatedBuilder(
      animation: CurvedAnimation(parent: _c, curve: Curves.easeInOut),
      builder: (_, child) =>
          Opacity(opacity: 1 - (1 - widget.low) * Curves.easeInOut.transform(_c.value), child: child),
      child: widget.child,
    );
  }
}
