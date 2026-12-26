import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/parking_permit.dart';
import '../texts_parking.dart';
import 'app_theme.dart';

/// The driver's own parking permit in the sheet of the map view: a tap asks
/// for its zone (layout by Susi, texts by Diana).
class PermitRow extends StatelessWidget {
  /// Where the driver is: the town the zone belongs to.
  final LatLng? me;
  const PermitRow({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    final permit = ParkingPermit.instance;
    return FutureBuilder(
      future: permit.load(),
      builder: (_, _) => ListenableBuilder(
        listenable: permit,
        builder: (context, _) => ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 56,
          leading: const Icon(Icons.badge_outlined),
          title: const Text(ParkingTexts.permitTitle),
          subtitle: Text(permit.zone.isEmpty ? ParkingTexts.permitNone : '${ParkingTexts.permitField} ${permit.zone}'),
          onTap: () => showDialog<void>(context: context, builder: (_) => _PermitDialog(me)),
        ),
      ),
    );
  }
}

class _PermitDialog extends StatefulWidget {
  final LatLng? me;
  const _PermitDialog(this.me);

  @override
  State<_PermitDialog> createState() => _PermitDialogState();
}

class _PermitDialogState extends State<_PermitDialog> {
  final _permit = ParkingPermit.instance;
  late final _text = TextEditingController(text: _permit.zone);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(String zone) {
    _permit.set(zone, widget.me);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text(ParkingTexts.permitTitle),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ParkingTexts.permitWhy, style: TextStyle(color: context.softTextColor)),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: 12,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: ParkingTexts.permitField, hintText: ParkingTexts.permitHint),
            onSubmitted: _set,
          ),
        ]),
        actions: [
          if (_permit.zone.isNotEmpty) TextButton(onPressed: () => _set(''), child: const Text(ParkingTexts.permitRemove)),
          FilledButton(onPressed: () => _set(_text.text), child: const Text(ParkingTexts.permitSave)),
        ],
      );
}
