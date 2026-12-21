import 'package:material_ui/material_ui.dart';

import '../logic/note_send.dart';
import '../services/api_config.dart';
import '../texts.dart';
import '../widgets/app_theme.dart';
import '../widgets/note_parts.dart';
import '../widgets/note_row.dart';

/// The list after the drive: the places where the driver entered something
/// other than the map says, to send as public notes to OpenStreetMap. A full
/// page, not a sheet: it cannot be swiped away by mistake. Back means "do
/// not send".
class NoteListPage extends StatefulWidget {
  final NoteSend send;
  const NoteListPage({super.key, required this.send});

  @override
  State<NoteListPage> createState() => _NoteListPageState();
}

class _NoteListPageState extends State<NoteListPage> {
  NoteSend get _s => widget.send;

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _onSend() async {
    if (await _s.needsConfirm()) {
      if (!mounted) return;
      final yes = await showDialog<bool>(context: context, builder: (_) => const _ConfirmDialog());
      if (yes != true) return; // nothing is sent, nothing is remembered
      await _s.confirmAnswered();
    }
    await _s.send();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _s,
      builder: (context, _) => PopScope(
        canPop: !_s.busy,
        child: Scaffold(
          backgroundColor: context.panelColor,
          body: SafeArea(
            child: _s.phase == SendPhase.done ? _success(context) : _list(context),
          ),
        ),
      ),
    );
  }

  Widget _success(BuildContext context) {
    final id = _s.noteId;
    return Semantics(
      liveRegion: true,
      label: Texts.osmSuccessAnnouncement,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle, size: 72, color: context.etaColor),
            const SizedBox(height: 16),
            Text(Texts.osmSuccessCount(_s.sentTotal),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, color: context.textColor)),
            if (id != null) ...[
              const SizedBox(height: 16),
              Semantics(
                label: Texts.osmSuccessLinkSemantics,
                child: Text(Texts.osmSuccessLink, style: TextStyle(fontSize: 16, color: context.linkColor)),
              ),
              SelectableText(ApiConfig.osmNoteUrl(id),
                  style: TextStyle(fontSize: 14, color: context.linkColor)),
            ],
            const SizedBox(height: 24),
            Semantics(
              button: true,
              label: Texts.osmDoneSemantics,
              excludeSemantics: true,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(160, 56)),
                onPressed: _close,
                child: const Text(Texts.osmDone),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final n = _s.notes.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        header: true,
        label: Texts.osmTitleSemantics,
        excludeSemantics: true,
        child: Text(Texts.osmListTitle,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: context.textColor)),
      ),
      const SizedBox(height: 4),
      Semantics(
        label: Texts.osmCountSemantics(n),
        excludeSemantics: true,
        child: Text(Texts.osmCount(n), style: TextStyle(fontSize: 14, color: context.softTextColor)),
      ),
      const SizedBox(height: 8),
      Text(Texts.osmListIntro, style: TextStyle(fontSize: 16, color: context.textColor)),
      const SizedBox(height: 12),
      const PublicNotice(),
      if (_s.phase == SendPhase.failed || _s.phase == SendPhase.partial) ...[
        const SizedBox(height: 12),
        SendProblem(send: _s),
      ],
    ]);
  }

  Widget _rows() => Column(children: [
        for (final n in _s.notes)
          NoteRow(
            note: n,
            checked: _s.selected.contains(n.id),
            notSent: _s.unsent.contains(n.id),
            onTap: _s.busy ? null : () => _s.toggle(n.id),
          ),
      ]);

  Widget _list(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final buttons = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: NoteButtons(send: _s, onSend: _onSend, onSkip: _close),
    );
    final footer = Material(
      elevation: 8,
      color: context.panelColor,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * 0.4),
        child: SingleChildScrollView(child: buttons),
      ),
    );
    if (landscape) {
      return Column(children: [
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: _header(context)),
            ),
            Expanded(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 16, 16, 16), child: _rows()),
            ),
          ]),
        ),
        footer,
      ]);
    }
    return Column(children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * 0.4),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: _header(context)),
      ),
      Expanded(
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: _rows()),
      ),
      footer,
    ]);
  }
}

/// The question before the first send (once per installation). "Abbrechen"
/// is the preselected button.
class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: Texts.osmConfirmSemantics,
      child: AlertDialog(
        title: const Text(Texts.osmConfirmTitle),
        content: const SingleChildScrollView(child: Text(Texts.osmConfirmBody)),
        actions: [
          TextButton(
            autofocus: true,
            style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(Texts.osmConfirmNo),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(Texts.osmConfirmYes),
          ),
        ],
      ),
    );
  }
}
