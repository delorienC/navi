import 'package:material_ui/material_ui.dart';

import '../models.dart';

/// Car, motorbike, bicycle, on foot. Four names do not fit beside their
/// symbols on a phone: they stand below them.
class ModeChoice extends StatelessWidget {
  final TravelMode mode;
  final bool iconsOnly;
  final ValueChanged<TravelMode> onMode;
  const ModeChoice({super.key, required this.mode, required this.iconsOnly, required this.onMode});

  static const _modes = [
    (TravelMode.car, Icons.directions_car, 'Auto'),
    (TravelMode.motorbike, Icons.two_wheeler, 'Motorrad'),
    (TravelMode.bike, Icons.directions_bike, 'Rad'),
    (TravelMode.foot, Icons.directions_walk, 'Fuß'),
  ];

  @override
  Widget build(BuildContext context) => SegmentedButton<TravelMode>(
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
          minimumSize: WidgetStatePropertyAll(Size(48, 48)),
          visualDensity: VisualDensity.standard,
        ),
        segments: [
          for (final (mode, icon, label) in _modes)
            ButtonSegment(
              value: mode,
              label: iconsOnly
                  ? Icon(icon, semanticLabel: label)
                  : SizedBox(
                      height: 48,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(children: [
                          Icon(icon, size: 22),
                          Text(label, maxLines: 1, style: const TextStyle(fontSize: 13)),
                        ]),
                      ),
                    ),
            ),
        ],
        selected: {mode},
        showSelectedIcon: false,
        onSelectionChanged: (s) => onMode(s.first),
      );
}
