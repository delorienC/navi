import 'package:material_ui/material_ui.dart';

import '../logic/sign_extra.dart';
import '../logic/time_window.dart';
import '../logic/trip_item.dart';
import '../texts_length.dart';
import '../texts_review.dart';
import '../texts_timed.dart';
import 'palette.dart';
import 'review_choices.dart';
import 'review_picture.dart';

const _lengths = [100, 200, 300, 500, 1000, 2000, 3000, 5000], _starts = [100, 200, 300, 400, 500];

/// "Was stand noch darunter?": what stands below the sign of [item], several at once.
/// Begins with what was read or added already. Null if closed without "Übernehmen".
Future<SignExtra?> chooseExtra(BuildContext context, TripItem item) => showModalBottomSheet<SignExtra>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => FractionallySizedBox(
    heightFactor: MediaQuery.orientationOf(context) == Orientation.landscape ? 1 : 0.85,
    child: SafeArea(child: ReviewExtraSheet(item.entry.extra ?? SignExtra.of(item.entry.reading))),
  ),
);

class ReviewExtraSheet extends StatefulWidget {
  final SignExtra start;
  const ReviewExtraSheet(this.start, {super.key});

  @override
  State<ReviewExtraSheet> createState() => _ReviewExtraSheetState();
}

class _ReviewExtraSheetState extends State<ReviewExtraSheet> {
  late TripWhat? _second = widget.start.second;
  late int? _length = widget.start.length, _begins = widget.start.begins;
  late TimeWindow? _hours = widget.start.hours;
  late SignArrow? _arrow = widget.start.arrow;
  late bool _wet = widget.start.wet, _lorries = widget.start.lorries;

  static const _bold = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);

  Widget _heading(String text, [String? semantics]) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, semanticsLabel: semantics, style: _bold),
    ),
  );

  /// One of several, or none: a second tap takes it back.
  Widget _chips<T>(List<(T, String, String?)> all, T? chosen, void Function(T? v) pick) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (value, label, semantics) in all)
        ChoiceChip(
          label: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(label, semanticsLabel: semantics, style: const TextStyle(fontSize: 18)),
            ),
          ),
          selected: value == chosen,
          onSelected: (on) => setState(() => pick(on ? value : null)),
        ),
    ],
  );

  /// The usual distances, and the one that was read if it is another.
  Widget _metres(List<int> usual, int? chosen, void Function(int? v) pick) => _chips<int>(
    [
      for (final m in {...usual, ?chosen}.toList()..sort()) (m, LengthTexts.shown(m), LengthTexts.spoken(m)),
    ],
    chosen,
    pick,
  );

  /// Both hours or none: the other one is set along, as it is most often.
  void _pick({int? from, int? to}) {
    var a = from ?? _hours?.from ?? (to == 6 * 60 ? 22 * 60 : 6 * 60);
    var b = to ?? _hours?.to ?? (from == 22 * 60 ? 6 * 60 : 22 * 60);
    if (a == b) from == null ? a = (b + 23 * 60) % TimeWindow.dayMinutes : b = (a + 60) % TimeWindow.dayMinutes;
    setState(() => _hours = TimeWindow(a, b));
  }

  Widget _hour(String label, int? value, void Function(int minutes) pick) => Expanded(
    child: DropdownButtonFormField<int>(
      // Afresh when the other field has set this one.
      key: ValueKey((label, value)),
      initialValue: value,
      isExpanded: true,
      isDense: false,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final m in {for (var h = 0; h < 24; h++) h * 60, ?value}.toList()..sort())
          DropdownMenuItem(value: m, child: Text(TimedTexts.withUhr(TimeWindow.hm(m)))),
      ],
      onChanged: (v) => v == null ? setState(() => _hours = null) : pick(v),
    ),
  );

  Widget _time() => Row(
    children: [
      _hour(ExtraTexts.from, _hours?.from, (m) => _pick(from: m)),
      const SizedBox(width: 8),
      _hour(ExtraTexts.to, _hours?.to, (m) => _pick(to: m)),
      if (_hours != null)
        IconButton(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
          icon: const Icon(Icons.close),
          tooltip: ExtraTexts.noHours,
          onPressed: () => setState(() => _hours = null),
        ),
    ],
  );

  Widget _below() {
    final second = _second;
    Future<void> choose() async {
      final what = await chooseWhat(context, numbersFirst: false);
      if (what != null && mounted) setState(() => _second = what);
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
            onPressed: choose,
            icon: second == null ? const Icon(Icons.add) : ReviewPicture(second, size: 40),
            label: Text(second == null ? ReviewTexts.pickSign : whatName(second), style: const TextStyle(fontSize: 18)),
          ),
        ),
        if (second != null)
          IconButton(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            icon: const Icon(Icons.close),
            tooltip: ExtraTexts.noSecond,
            onPressed: () => setState(() => _second = null),
          ),
      ],
    );
  }

  Widget _switch(String title, String? semantics, bool value, void Function(bool v) set) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title, semanticsLabel: semantics, style: _bold),
    value: value,
    onChanged: (v) => setState(() => set(v)),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Semantics(
          header: true,
          child: const Text(
            ExtraTexts.title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(ExtraTexts.second),
              _below(),
              _heading(ExtraTexts.length, ExtraTexts.lengthSemantics),
              _metres(_lengths, _length, (v) => _length = v),
              _heading(ExtraTexts.begins, ExtraTexts.beginsSemantics),
              _metres(_starts, _begins, (v) => _begins = v),
              _heading(ExtraTexts.hours),
              _time(),
              const SizedBox(height: 16),
              _chips<SignArrow>(
                const [
                  (SignArrow.left, ExtraTexts.left, ExtraTexts.leftSemantics),
                  (SignArrow.right, ExtraTexts.right, ExtraTexts.rightSemantics),
                ],
                _arrow,
                (v) => _arrow = v,
              ),
              const SizedBox(height: 8),
              _switch(ExtraTexts.wet, null, _wet, (v) => _wet = v),
              _switch(ExtraTexts.lorries, ExtraTexts.lorriesSemantics, _lorries, (v) => _lorries = v),
            ],
          ),
        ),
      ),
      // Large text stops growing here: both words stay whole.
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56), padding: const EdgeInsets.all(8)),
                  onPressed: () => Navigator.pop(context),
                  child: const Text(ReviewTexts.cancel, style: _bold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: navGreen,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 56),
                    padding: const EdgeInsets.all(8),
                  ),
                  onPressed: () => Navigator.pop(
                    context,
                    SignExtra(
                      second: _second,
                      hours: _hours,
                      length: _length,
                      begins: _begins,
                      arrow: _arrow,
                      wet: _wet,
                      lorries: _lorries,
                    ),
                  ),
                  child: const Text(ExtraTexts.take, style: _bold),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
