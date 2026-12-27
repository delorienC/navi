import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../texts_parking.dart';
import '../texts_screen.dart';
import 'parking_list.dart';

/// What can be done with the destination: save it, look for a car park there.
class PlaceMenu extends StatelessWidget {
  final NaviController controller;
  final void Function(String message) onSaved;
  const PlaceMenu({super.key, required this.controller, required this.onSaved});

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert),
        onSelected: (v) async {
          if (v == 'park') return showParking(context, controller);
          await controller.saveFavorite(home: v == 'home');
          onSaved(v == 'home' ? ScreenTexts.savedAsHome : ScreenTexts.savedAsWork);
        },
        itemBuilder: (_) => [
          if (controller.mode.motor) const PopupMenuItem(value: 'park', child: Text(ParkingTexts.title)),
          const PopupMenuItem(value: 'home', child: Text(ScreenTexts.saveAsHome)),
          const PopupMenuItem(value: 'work', child: Text(ScreenTexts.saveAsWork)),
        ],
      );
}
