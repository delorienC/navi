import 'package:material_ui/material_ui.dart';

import '../logic/drive_hints.dart';
import '../logic/navi_controller.dart';
import '../logic/voice_control.dart';
import '../logic/voice_cue.dart';
import '../logic/camera_watch.dart';
import 'camera_badges.dart';
import 'head_up_view.dart';

/// The head-up view for the navigation in [c], with what the camera sees.
Widget headUpViewOf(NaviController c, DriveHints hints) => ListenableBuilder(
  listenable: Listenable.merge([CameraWatch.instance, c.mic]),
  builder: (context, _) => _view(c, hints),
);

Widget _view(NaviController c, DriveHints hints) {
  final asks = c.mic.bannerAsks, read = c.mic.bannerKnown, camera = CameraWatch.instance;
  return HeadUpView(
    nav: c.nav,
    mode: c.engine!.route.mode,
    speed: c.speed,
    limit: c.limits.shownLimit,
    over: c.limits.over,
    seen: read != null ? cueOfSeen(read) : (c.mic.bannerSeen && c.mic.cue?.kind != CueKind.limit ? c.mic.cue : null),
    asked: asks == null ? null : cueOfSeen(asks),
    camera: camera.running ? camera.state : null,
    agrees: camera.agrees != null,
    brakeHint: hints.brakeHint,
    gpsLost: c.gpsLost,
    rerouting: c.rerouting,
    offline: c.rerouteFailed,
    showHint: !c.headUpHintSeen,
    onHintSeen: c.markHeadUpHintSeen,
    onClose: c.closeHeadUp,
  );
}
