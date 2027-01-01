import 'package:material_ui/material_ui.dart';

import '../logic/seen_signs.dart';
import '../logic/voice_control.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../texts_camera.dart';
import 'camera_badges.dart';
import 'cue_sign.dart';
import 'palette.dart';

/// What the microphone understood (green) or did not (amber), at the top of
/// the screen for a few seconds; in dark what the camera only read
/// and how it is aligned. The reasons in red
/// stay under the microphone, see `MicPills`.
class MicBanner extends StatelessWidget {
  final VoiceControl mic;
  final double fontSize;

  const MicBanner({super.key, required this.mic, this.fontSize = 16});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: mic,
    builder: (context, _) {
      final text = mic.banner;
      if (text == null) return const SizedBox.shrink();
      final unclear = mic.bannerUnclear;
      final asks = mic.bannerAsks;
      final camera = mic.bannerRead != null || mic.bannerAim;
      return TweenAnimationBuilder<double>(
        key: ValueKey(text),
        tween: Tween(begin: 0.3, end: 1),
        duration: const Duration(milliseconds: 200),
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: asks != null
            ? _asks(text, asks)
            : mic.bannerSeen
            ? _seen(text)
            : MicPill(
                semantics: text == CameraTexts.slow ? CameraTexts.slowSemantics : null,
                icon: camera ? Icons.photo_camera : (unclear ? Icons.help_outline : Icons.check),
                text: text,
                // Dark: it changed nothing.
                color: camera ? ink : (unclear ? unclearAmber : navGreen),
                maxLines: unclear ? 4 : null,
                fontSize: fontSize,
                minHeight: 44,
              ),
      );
    },
  );

  /// A sign that may only be for those who turn off: its picture, the question and a
  /// button that puts it in.
  Widget _asks(String text, Seen what) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: MicPill.maxWidth, minHeight: 56),
    child: Material(
      key: const ValueKey('camera-question'),
      color: warnAmber,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: SizedBox.square(dimension: 40, child: CueSign(cueOfSeen(what), 40))),
            const SizedBox(width: 8),
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Semantics(
                      liveRegion: true,
                      label: mic.bannerGlimpsed
                          ? CameraTexts.glimpsedSemantics(seenName(what))
                          : mic.bannerPlate?.kind == PlateKind.wet
                          ? CameraTexts.wetSemantics(seenName(what))
                          : CameraTexts.unsureSemantics(seenName(what, mic.bannerPlate)),
                      excludeSemantics: true,
                      child: Text(text, style: _words(ink)),
                    ),
                  ),
                  // Always side by side, also where they do not fit beside the question.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 16, // they are hit while driving
                      children: [
                        _button(CameraTexts.accept, CameraTexts.acceptSemantics(seenName(what)), ink, mic.acceptSeen),
                        _button(CameraTexts.refuse, CameraTexts.refuseSemantics(seenName(what)), ink, mic.refuseSeen),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  TextStyle _words(Color color) => TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.bold);

  Widget _button(String text, String semantics, Color color, VoidCallback onPressed) => TextButton(
    style: TextButton.styleFrom(foregroundColor: color, minimumSize: const Size(64, 56)),
    onPressed: onPressed,
    child: Text(
      text,
      semanticsLabel: semantics,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.bold,
        decoration: TextDecoration.underline,
        decorationColor: color,
      ),
    ),
  );

  /// What the camera put in, with a button that takes it back. The button stands below
  /// the words where they would get too narrow beside it.
  Widget _seen(String text) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: MicPill.maxWidth, minHeight: 56),
    child: Material(
      key: const ValueKey('camera-banner'),
      color: navGreen,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
              child: Semantics(
                liveRegion: true,
                label: CameraTexts.enteredSemantics(text),
                excludeSemantics: true,
                child: Text(text, style: _words(Colors.white)),
              ),
            ),
            _button(CameraTexts.reject, CameraTexts.rejectSemantics, Colors.white, mic.rejectSeen),
          ],
        ),
      ),
    ),
  );
}

/// Makes room for the message: [child] fades out while one is shown.
class FadesUnderMicBanner extends StatelessWidget {
  final VoiceControl mic;
  final Widget child;

  const FadesUnderMicBanner({super.key, required this.mic, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: mic,
    child: child,
    builder: (_, child) => IgnorePointer(
      ignoring: mic.banner != null,
      child: AnimatedOpacity(
        opacity: mic.banner != null ? 0 : 1,
        duration: const Duration(milliseconds: 200),
        child: child,
      ),
    ),
  );
}

/// One message of the microphone. It takes the room it is given and wraps.
class MicPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onTap;
  final int? maxLines;
  final double fontSize;
  final double minHeight;

  /// Read out instead of [text].
  final String? semantics;

  const MicPill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
    this.onTap,
    this.maxLines,
    this.fontSize = 16,
    this.minHeight = 0,
    this.semantics,
  });

  /// Widest a pill gets.
  static const maxWidth = 320.0;

  /// Letters from which a message counts as long.
  static const longText = 48;

  /// Letters larger than this leave no room for the icon.
  static const largeText = 24.0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth, minHeight: minHeight),
    child: Semantics(
      liveRegion: true,
      label: semantics ?? text,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          key: const ValueKey('mic-pill'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // A long message and large letters get the room of the icon: fewer lines.
              if (text.length <= longText && MediaQuery.textScalerOf(context).scale(fontSize) <= largeText) ...[
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
