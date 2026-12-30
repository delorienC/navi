import 'package:material_ui/material_ui.dart';

import '../logic/battery_use.dart';
import '../logic/battery_watch.dart';
import '../services/format.dart';
import '../texts_battery.dart';
import 'app_theme.dart';
import 'road_data_questions.dart';

String _number(double v) => (v < 0 ? 0.0 : v).toStringAsFixed(1).replaceAll('.', ',');

String _spokenTime(double seconds) {
  final m = (seconds / 60).round();
  return m < 60 ? BatteryTexts.minutesSpoken(m) : BatteryTexts.hoursSpoken(m ~/ 60, m % 60);
}

/// What the battery lost: the drive that is on, a comparison and the last drives.
class BatteryPage extends StatelessWidget {
  final BatteryWatch? watch;
  const BatteryPage({super.key, this.watch});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const BatteryPage()));

  @override
  Widget build(BuildContext context) {
    final w = watch ?? BatteryWatch.instance;
    return Scaffold(
      appBar: AppBar(title: const Text(BatteryTexts.title)),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListenableBuilder(
              listenable: w,
              builder: (context, _) =>
                  ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: _content(context, w)),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, BatteryWatch w) {
    final current = w.current;
    final all = [?current, ...w.drives];
    return [
      Text(BatteryTexts.wholePhone, style: TextStyle(color: context.softTextColor)),
      if (w.unknown ?? false) _sentence(BatteryTexts.unknown) else if (all.isEmpty) _sentence(BatteryTexts.empty),
      if (current != null && w.unknown != true) ...[_heading(BatteryTexts.current), _Current(current)],
      if (all.isNotEmpty) ...[_heading(BatteryTexts.compare), ..._comparison(context, all)],
      if (w.drives.isNotEmpty) ...[
        _heading(BatteryTexts.last),
        for (final d in w.drives) _Drive(d),
        const SizedBox(height: 24),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: () => _delete(context, w),
          child: const Text(BatteryTexts.delete),
        ),
      ],
    ];
  }

  Widget _sentence(String text) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Text(text, style: const TextStyle(fontSize: 16)),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
    ),
  );

  List<Widget> _comparison(BuildContext context, List<DriveUse> all) {
    Widget row(String name, bool Function(UseState) fits) => _Compared(name, useWhere(all, fits));
    return [
      row(BatteryTexts.viewMap, (s) => s.view == UseView.map),
      row(BatteryTexts.viewHeadUp, (s) => s.view == UseView.headUp),
      row(BatteryTexts.viewHidden, (s) => s.view == UseView.hidden),
      Divider(color: context.lineColor),
      row(BatteryTexts.micOn, (s) => s.mic),
      row(BatteryTexts.micOff, (s) => !s.mic),
      // Only for those who tried it.
      if (all.any((d) => d.parts.keys.any((s) => s.camera))) ...[
        Divider(color: context.lineColor),
        row(BatteryTexts.cameraOn, (s) => s.camera),
        row(BatteryTexts.cameraOff, (s) => !s.camera),
      ],
    ];
  }

  Future<void> _delete(BuildContext context, BatteryWatch w) async {
    final yes = await askRoadData(context, BatteryTexts.deleteTitle, BatteryTexts.deleteBody, BatteryTexts.deleteYes);
    if (yes) await w.clear();
  }
}

/// The drive that is on, the use per hour in big figures.
class _Current extends StatelessWidget {
  final DriveUse drive;
  const _Current(this.drive);

  @override
  Widget build(BuildContext context) {
    final total = drive.total, perHour = total.perHour;
    final charging = total.seconds == 0 && drive.pluggedSeconds > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.raisedColor, borderRadius: BorderRadius.circular(12)),
      child: Semantics(
        container: true,
        excludeSemantics: true,
        label: _spoken(drive),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (perHour == null)
              Text(
                charging ? BatteryTexts.pluggedWhole : BatteryTexts.tooLittle,
                style: TextStyle(fontSize: 16, color: context.textColor),
              )
            else ...[
              Text(
                BatteryTexts.perHour(_number(perHour)),
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, color: context.textColor),
              ),
              Text(
                BatteryTexts.used(_number(total.percent), formatDuration(total.seconds)),
                style: TextStyle(fontSize: 16, color: context.softTextColor),
              ),
            ],
            if (!charging && drive.pluggedSeconds >= 60)
              Text(
                BatteryTexts.pluggedPart(formatDuration(drive.pluggedSeconds)),
                style: TextStyle(color: context.softTextColor),
              ),
          ],
        ),
      ),
    );
  }
}

String _spoken(DriveUse d) {
  final total = d.total, perHour = total.perHour;
  if (total.seconds == 0 && d.pluggedSeconds > 0) return BatteryTexts.pluggedWholeSpoken;
  return [
    perHour == null
        ? BatteryTexts.tooLittle
        : BatteryTexts.driveSpoken(_number(total.percent), _spokenTime(total.seconds), _number(perHour)),
    if (d.pluggedSeconds >= 60) BatteryTexts.pluggedPartSpoken(_spokenTime(d.pluggedSeconds)),
  ].join(' ');
}

/// One line of the comparison: the name, the time measured and the use per hour.
class _Compared extends StatelessWidget {
  final String name;
  final UsePart part;
  const _Compared(this.name, this.part);

  @override
  Widget build(BuildContext context) {
    final perHour = part.perHour;
    final large = MediaQuery.textScalerOf(context).scale(10) >= 13;
    final value = perHour == null
        ? Text(
            BatteryTexts.tooLittle,
            textAlign: large ? TextAlign.start : TextAlign.end,
            style: TextStyle(fontSize: 16, color: context.softTextColor),
          )
        : Text(
            BatteryTexts.perHour(_number(perHour)),
            textAlign: large ? TextAlign.start : TextAlign.end,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: perHour == null ? '$name: ${BatteryTexts.tooLittle}' : BatteryTexts.perHourSpoken(name, _number(perHour)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontSize: 16)),
                    if (large) value,
                    if (part.seconds > 0)
                      Text(formatDuration(part.seconds), style: TextStyle(color: context.softTextColor)),
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 12), Expanded(flex: 3, child: value)],
            ],
          ),
        ),
      ),
    );
  }
}

class _Drive extends StatelessWidget {
  final DriveUse drive;
  const _Drive(this.drive);

  @override
  Widget build(BuildContext context) {
    final at = drive.start, total = drive.total, perHour = total.perHour;
    final date = '${at.day}.${at.month}.${at.year}, ${formatClock(at)}';
    final soft = TextStyle(color: context.softTextColor);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$date. ${_spoken(drive)}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(date, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (total.seconds == 0)
              Text(BatteryTexts.pluggedWhole, style: soft)
            else ...[
              Text(
                perHour == null
                    ? BatteryTexts.tooLittle
                    : BatteryTexts.drive(_number(total.percent), formatDuration(total.seconds), _number(perHour)),
                style: soft,
              ),
              if (drive.pluggedSeconds >= 60)
                Text(BatteryTexts.pluggedPart(formatDuration(drive.pluggedSeconds)), style: soft),
            ],
          ],
        ),
      ),
    );
  }
}
