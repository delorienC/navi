import 'package:material_ui/material_ui.dart';

import '../logic/drive_notes.dart';
import '../logic/note_text.dart';
import '../texts.dart';
import 'app_theme.dart';

/// One place on the list after the drive: the whole card is a tick box.
class NoteRow extends StatelessWidget {
  final DriveNote note;
  final bool checked;
  final bool notSent;

  /// Null while sending: the row is locked.
  final VoidCallback? onTap;

  const NoteRow({super.key, required this.note, required this.checked, required this.notSent, this.onTap});

  @override
  Widget build(BuildContext context) {
    final row = noteRowText(note);
    final place = notePlaceText(note);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        container: true,
        checked: checked,
        label: [Texts.osmRowSemantics(row, checked), place, if (notSent) Texts.osmNotSentSemantics].join(' '),
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: context.raisedColor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: ExcludeSemantics(
                        child: Checkbox(
                          value: checked,
                          onChanged: onTap == null ? null : (_) => onTap!(),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          side: BorderSide(color: scheme.outline, width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(row, style: TextStyle(fontSize: 16, color: context.textColor)),
                      const SizedBox(height: 2),
                      Text(place, style: TextStyle(fontSize: 14, color: context.softTextColor)),
                      if (notSent)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(children: [
                            Icon(Icons.error_outline, size: 18, color: scheme.error),
                            const SizedBox(width: 4),
                            Text(Texts.osmNotSent,
                                style: TextStyle(fontSize: 14, color: scheme.error)),
                          ]),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(width: 12),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
