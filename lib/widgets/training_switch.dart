import 'package:material_ui/material_ui.dart';

import '../services/training_folder.dart';
import '../texts_camera.dart';

/// The switch that puts photos of signs where a computer can fetch them; only on phones
/// where no other app can read them there.
class TrainingSwitch extends StatefulWidget {
  final bool on;
  final ValueChanged<bool> onChanged;

  /// A line in the style of the sheet.
  final Widget Function(String text) note;
  const TrainingSwitch({super.key, required this.on, required this.onChanged, required this.note});

  @override
  State<TrainingSwitch> createState() => _TrainingSwitchState();
}

class _TrainingSwitchState extends State<TrainingSwitch> {
  late final _possible = TrainingFolder.possible();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _possible,
    builder: (context, possible) => possible.data != true
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(CameraTexts.trainingTitle),
                value: widget.on,
                onChanged: widget.onChanged,
              ),
              widget.note(CameraTexts.trainingNote),
            ],
          ),
  );
}
