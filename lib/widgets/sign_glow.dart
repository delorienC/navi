import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// A soft amber glow behind a sign that needs a look now, once per second. The
/// sign itself stays fully visible. With reduced motion the glow stands still.
class SignGlow extends StatefulWidget {
  final double size;
  final Widget child;

  const SignGlow({super.key, required this.size, required this.child});

  /// How far the glow reaches beyond the sign.
  static const reach = 6.0;
  static const _low = 0.25;

  @override
  State<SignGlow> createState() => _SignGlowState();
}

class _SignGlowState extends State<SignGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 500), value: 1);
  late final Animation<double> _opacity =
      Tween(begin: SignGlow._low, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.73; // 0.8 opacity
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            left: -SignGlow.reach,
            top: -SignGlow.reach,
            right: -SignGlow.reach,
            bottom: -SignGlow.reach,
            child: FadeTransition(
              opacity: _opacity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: warnAmber,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [BoxShadow(color: warnAmber, blurRadius: 8)],
                ),
              ),
            ),
          ),
          widget.child,
        ]),
      );
}
