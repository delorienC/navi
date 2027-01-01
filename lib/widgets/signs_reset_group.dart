import 'package:material_ui/material_ui.dart';

import '../logic/signs_reset.dart';
import '../texts_reset.dart';
import 'app_theme.dart';

/// Forgets the marked signs after a question, and brings them back; the last thing in the
/// sheet of the map view.
class SignsResetGroup extends StatefulWidget {
  final SignsReset reset;
  const SignsResetGroup(this.reset, {super.key});

  @override
  State<SignsResetGroup> createState() => _SignsResetGroupState();
}

class _SignsResetGroupState extends State<SignsResetGroup> {
  SignsReset get _reset => widget.reset;
  DateTime? _savedAt;
  String? _result;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final at = await _reset.savedAt();
    if (mounted) setState(() => _savedAt = at);
  }

  Future<void> _run(Future<bool> Function() what, String done, String failed) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    final well = await what();
    await _look();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = well ? done : failed;
    });
  }

  Future<void> _ask() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text(ResetTexts.question),
        content: const Text(ResetTexts.about),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text(ResetTexts.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.dangerColor, minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(ResetTexts.confirm),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _run(_reset.reset, ResetTexts.done, ResetTexts.failed);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reset.changes,
    builder: (context, _) {
      final can = _reset.allowed && !_busy, at = _savedAt, result = _result;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 56),
              foregroundColor: context.dangerColor,
              side: can ? BorderSide(color: context.dangerColor) : null,
            ),
            onPressed: can ? _ask : null,
            child: const Text(ResetTexts.button, textAlign: TextAlign.center),
          ),
          if (at != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
              onPressed: can ? () => _run(_reset.bringBack, ResetTexts.broughtBack, ResetTexts.notBroughtBack) : null,
              child: Text(ResetTexts.bringBack(at), textAlign: TextAlign.center),
            ),
          ],
          if (!_reset.allowed) _line(ResetTexts.onlyStanding, context.softTextColor),
          Semantics(liveRegion: true, child: result == null ? null : _line(result, null)),
        ],
      );
    },
  );

  Widget _line(String text, Color? color) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: TextStyle(color: color)),
  );
}
