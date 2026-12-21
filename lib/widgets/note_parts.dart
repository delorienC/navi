import 'package:material_ui/material_ui.dart';

import '../logic/note_send.dart';
import '../services/osm_notes_service.dart';
import '../texts.dart';
import 'app_theme.dart';

/// "A report is public": always visible, above the list, never folded away.
class PublicNotice extends StatelessWidget {
  const PublicNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final text = dark ? const Color(0xFFFFE2A0) : const Color(0xFF3B2A00);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF3A2E10) : const Color(0xFFFFF3D6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.public, color: text),
        const SizedBox(width: 10),
        Expanded(
          child: Text('${Texts.osmPublicNotice} ${Texts.osmPublicNotice2}',
              style: TextStyle(fontSize: 14, color: text)),
        ),
      ]),
    );
  }
}

/// What went wrong with the last try, in Diana's words.
String sendProblemText(NoteSend s) {
  if (s.phase == SendPhase.partial) return Texts.osmPartial(s.okCount, s.tried);
  return switch (s.failure) {
    NoteFailure.offline => Texts.osmErrorOffline,
    NoteFailure.rejected => Texts.osmErrorRejected,
    _ => Texts.osmErrorFailed,
  };
}

/// The line that says the last try did not work.
class SendProblem extends StatelessWidget {
  final NoteSend send;
  const SendProblem({super.key, required this.send});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.error_outline, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(sendProblemText(send), style: TextStyle(fontSize: 16, color: color)),
        ),
      ]),
    );
  }
}

/// The two buttons at the bottom. The main button is never the default: it
/// is off until a place is ticked.
class NoteButtons extends StatelessWidget {
  final NoteSend send;
  final VoidCallback onSend;
  final VoidCallback onSkip;

  const NoteButtons({super.key, required this.send, required this.onSend, required this.onSkip});

  @override
  Widget build(BuildContext context) {
    final retry = send.phase == SendPhase.partial || send.phase == SendPhase.failed;
    final label = send.busy
        ? Texts.osmSending
        : retry
            ? Texts.osmRetryButton
            : Texts.osmSendCount(send.selected.length);
    final main = Semantics(
      button: true,
      enabled: send.canSend,
      label: send.busy
          ? Texts.osmSendingAnnouncement
          : send.canSend
              ? Texts.osmSendCountSemantics(send.selected.length)
              : Texts.osmSendDisabledSemantics,
      excludeSemantics: true,
      child: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(160, 56)),
        onPressed: send.canSend ? onSend : null,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (send.busy) ...[
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ]),
      ),
    );
    final skip = Semantics(
      button: true,
      label: Texts.osmSkipSemantics,
      excludeSemantics: true,
      child: TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(160, 56)),
        onPressed: send.busy ? null : onSkip,
        child: Text(retry ? Texts.osmCloseButton : Texts.osmSkip, textAlign: TextAlign.center),
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > 560;
      if (wide) {
        return Row(children: [
          Expanded(child: skip),
          const SizedBox(width: 12),
          Expanded(child: main),
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        main,
        const SizedBox(height: 12),
        skip,
      ]);
    });
  }
}
