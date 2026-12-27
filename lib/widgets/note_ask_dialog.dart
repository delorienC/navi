import 'package:material_ui/material_ui.dart';

import '../texts.dart';

/// The answer to the question before the drive. [remember] is the tick on
/// "Nicht mehr fragen".
class NoteAnswer {
  final bool send;
  final bool remember;
  const NoteAnswer({required this.send, this.remember = false});
}

/// Asks whether the notes of this drive may go to OpenStreetMap. The back key counts as "No" for this drive only.
Future<NoteAnswer> askNoteSending(BuildContext context) async {
  final answer = await showDialog<NoteAnswer>(context: context, builder: (_) => const _NoteAskDialog());
  return answer ?? const NoteAnswer(send: false);
}

class _NoteAskDialog extends StatefulWidget {
  const _NoteAskDialog();

  @override
  State<_NoteAskDialog> createState() => _NoteAskDialogState();
}

class _NoteAskDialogState extends State<_NoteAskDialog> {
  bool _remember = false;

  void _answer(bool send) => Navigator.pop(context, NoteAnswer(send: send, remember: _remember));

  @override
  Widget build(BuildContext context) {
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    const size = Size(0, 56);
    final yes = FilledButton(
      key: const ValueKey('note-ask-yes'),
      style: FilledButton.styleFrom(minimumSize: size),
      onPressed: () => _answer(true),
      child: Semantics(label: Texts.osmAskYesSemantics, excludeSemantics: true, child: const Text(Texts.osmAskYes)),
    );
    final no = OutlinedButton(
      key: const ValueKey('note-ask-no'),
      style: OutlinedButton.styleFrom(minimumSize: size),
      onPressed: () => _answer(false),
      child: Semantics(label: Texts.osmAskNoSemantics, excludeSemantics: true, child: const Text(Texts.osmAskNo)),
    );
    return AlertDialog(
      title: const Text(Texts.osmAskTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(Texts.osmAskBody),
          CheckboxListTile(
            key: const ValueKey('note-ask-never'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            minTileHeight: 56,
            title: Semantics(
              label: Texts.osmAskNeverSemantics,
              excludeSemantics: true,
              child: const Text(Texts.osmAskNever),
            ),
            value: _remember,
            onChanged: (v) => setState(() => _remember = v ?? false),
          ),
          const SizedBox(height: 8),
          if (landscape)
            Row(
              children: [
                Expanded(child: no),
                const SizedBox(width: 12),
                Expanded(child: yes),
              ],
            )
          else ...[
            yes,
            const SizedBox(height: 8),
            no,
          ],
        ],
      ),
    );
  }
}
