import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/day_night.dart';
import '../logic/map_view.dart';
import '../logic/navi_controller.dart';
import '../logic/note_center.dart';
import '../logic/note_settings.dart';
import '../logic/road_data.dart';
import '../logic/signs_reset.dart';
import '../services/format.dart';
import '../services/headset_mic.dart';
import '../texts.dart';
import '../texts_battery.dart';
import '../texts_caution.dart';
import '../texts_mic.dart';
import '../texts_road_data.dart';
import '../texts_sign_dots.dart';
import 'app_theme.dart';
import 'battery_page.dart';
import 'camera_switch.dart';
import 'note_settings_group.dart';
import 'permit_row.dart';
import 'review_menu_entry.dart';
import 'road_data_page.dart';
import 'signs_reset_group.dart';
import 'training_switch.dart';

/// The sheet to set the map view: three rows
/// of segmented buttons, every choice works at once, the map stays visible.
Future<void> showMapViewSheet(
  BuildContext context, {
  required MapViewSettings settings,
  required ValueChanged<MapViewSettings> onChanged,
  DayNight? night,
  required NaviController c,
}) {
  final size = MediaQuery.sizeOf(context);
  final landscape = size.width > size.height;
  return showModalBottomSheet<void>(
    context: context,
    barrierColor: Colors.transparent,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: landscape ? size.width * 0.6 : size.width,
      maxHeight: size.height * (landscape ? 0.9 : 0.55),
    ),
    builder: (_) => MapViewPanel(
      settings: settings,
      onChanged: onChanged,
      night: night,
      me: c.me,
      notes: c.noteSettings,
      onNotes: c.setNoteSettings,
      review: ReviewSheetButton(c),
      reset: SignsResetGroup(SignsReset(c)),
    ),
  );
}

class MapViewPanel extends StatefulWidget {
  final MapViewSettings settings;
  final ValueChanged<MapViewSettings> onChanged;

  /// Tells when the map gets dark or light by itself.
  final DayNight? night;

  /// Where the driver is, for the parking permit.
  final LatLng? me;
  final NoteSettings notes;
  final ValueChanged<NoteSettings>? onNotes;

  /// Leads to the signs of the last days.
  final ReviewSheetButton? review;

  /// Forgets what was marked; the last thing in the sheet.
  final SignsResetGroup? reset;

  const MapViewPanel({
    super.key,
    required this.settings,
    required this.onChanged,
    this.night,
    this.me,
    this.notes = const NoteSettings(),
    this.onNotes,
    this.review,
    this.reset,
  });

  @override
  State<MapViewPanel> createState() => _MapViewPanelState();
}

class _MapViewPanelState extends State<MapViewPanel> {
  late MapViewSettings _s = widget.settings;
  late NoteSettings _n = widget.notes;
  bool _bluetooth = false; // this phone can switch to a headset

  @override
  void initState() {
    super.initState();
    PlatformHeadsetMic.supported().then((can) {
      if (mounted && can) setState(() => _bluetooth = true);
    });
  }

  void _set(MapViewSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  Widget _segments<T extends Enum>(List<(T, String, String)> options, T value, void Function(T) pick) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(minimumSize: const Size(0, 48)),
      segments: [
        for (final (v, text, label) in options)
          ButtonSegment<T>(
            value: v,
            label: Semantics(label: label, excludeSemantics: true, child: Text(text)),
          ),
      ],
      selected: {value},
      onSelectionChanged: (s) => pick(s.first),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
  );

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: TextStyle(color: context.softTextColor)),
  );

  Widget _nextChange() {
    final night = widget.night;
    if (night == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: night,
      builder: (context, _) {
        final next = night.next;
        if (next == null) return const SizedBox.shrink();
        final time = formatClock(next.at);
        return Semantics(
          label: next.dark ? Texts.mapDarkFromLabel(time) : Texts.mapLightFromLabel(time),
          excludeSemantics: true,
          child: _note(next.dark ? Texts.mapDarkFrom(time) : Texts.mapLightFrom(time)),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(Texts.mapViewTitle, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: Texts.close,
                  iconSize: 26,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heading(Texts.mapZoomHeading),
                  _segments(
                    [
                      (MapZoom.near, Texts.mapZoomNear, Texts.mapZoomNear),
                      (MapZoom.normal, Texts.mapZoomNormal, Texts.mapZoomNormal),
                      (MapZoom.far, Texts.mapZoomFar, Texts.mapZoomFar),
                    ],
                    _s.zoom,
                    (v) => _set(_s.copyWith(zoom: v)),
                  ),
                  _note(Texts.mapZoomAutoNote),
                  _heading(Texts.mapOrientationHeading),
                  _segments(
                    [
                      (MapOrientation.heading, Texts.mapOrientationUp, Texts.mapOrientationUpLabel),
                      (MapOrientation.north, Texts.mapOrientationNorth, Texts.mapOrientationNorthLabel),
                    ],
                    _s.orientation,
                    (v) => _set(_s.copyWith(orientation: v)),
                  ),
                  _note(Texts.mapOrientationNote),
                  _heading(Texts.mapStyleHeading),
                  _segments(
                    [
                      (MapStyle.pale, Texts.mapStylePale, Texts.mapStylePale),
                      (MapStyle.normal, Texts.mapStyleNormal, Texts.mapStyleNormal),
                    ],
                    _s.style,
                    (v) => _set(_s.copyWith(style: v)),
                  ),
                  _note(Texts.mapStyleNote),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(SignDotTexts.switchTitle),
                    subtitle: const Text(SignDotTexts.switchNote),
                    value: _s.signDots,
                    onChanged: (v) => _set(_s.copyWith(signDots: v)),
                  ),
                  _heading(Texts.mapNightHeading),
                  _segments(
                    [
                      (NightMap.automatic, Texts.mapNightAutomatic, Texts.mapNightAutomaticLabel),
                      (NightMap.always, Texts.mapNightAlways, Texts.mapNightAlwaysLabel),
                      (NightMap.never, Texts.mapNightNever, Texts.mapNightNeverLabel),
                    ],
                    _s.night,
                    (v) => _set(_s.copyWith(night: v)),
                  ),
                  if (_s.night == NightMap.automatic) _nextChange(),
                  _note(Texts.mapNightNote),
                  _heading(Texts.appearanceHeading),
                  _segments(
                    [
                      (Appearance.light, Texts.appearanceLight, Texts.appearanceLightLabel),
                      (Appearance.dark, Texts.appearanceDark, Texts.appearanceDarkLabel),
                      (Appearance.system, Texts.appearanceSystem, Texts.appearanceSystemLabel),
                    ],
                    _s.appearance,
                    (v) => _set(_s.copyWith(appearance: v)),
                  ),
                  _note(Texts.appearanceNote),
                  ListenableBuilder(
                    listenable: RoadData.instance,
                    builder: (context, _) => !RoadData.instance.useful
                        ? const SizedBox.shrink()
                        : ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.download_for_offline_outlined),
                            title: const Text(RoadDataTexts.title),
                            onTap: () => RoadDataPage.open(context),
                          ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.battery_std_outlined),
                    title: const Text(BatteryTexts.title),
                    onTap: () => BatteryPage.open(context),
                  ),
                  PermitRow(me: widget.me),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(Texts.fineSwitchTitle, semanticsLabel: Texts.fineSwitchSemantics),
                    value: _s.showFine,
                    onChanged: (v) => _set(_s.copyWith(showFine: v)),
                  ),
                  _note(Texts.fineSwitchNote),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(CautionTexts.switchTitle, semanticsLabel: CautionTexts.switchSemantics),
                    value: _s.caution,
                    onChanged: (v) => _set(_s.copyWith(caution: v)),
                  ),
                  _note(CautionTexts.switchNote),
                  if (_bluetooth) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(MicTexts.bluetoothTitle, semanticsLabel: MicTexts.bluetoothSemantics),
                      value: _s.bluetoothMic,
                      onChanged: (v) => _set(_s.copyWith(bluetoothMic: v)),
                    ),
                    _note(MicTexts.bluetoothNote),
                  ],
                  CameraSwitch(
                    on: _s.cameraTest,
                    onChanged: (v) => _set(_s.copyWith(cameraTest: v, training: v && _s.training)),
                    all: _s.allSigns,
                    onAll: (v) => _set(_s.copyWith(allSigns: v)),
                    training: TrainingSwitch(
                      on: _s.training,
                      onChanged: (v) => _set(_s.copyWith(training: v)),
                      note: _note,
                    ),
                    note: _note,
                  ),
                  if (widget.onNotes != null && NoteCenter.enabled)
                    NoteSettingsGroup(
                      settings: _n,
                      onChanged: (n) {
                        setState(() => _n = n);
                        widget.onNotes!(n);
                      },
                    ),
                  ?widget.review,
                  ?widget.reset,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
