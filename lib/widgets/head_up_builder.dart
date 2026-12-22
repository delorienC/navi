import 'package:material_ui/material_ui.dart';

import '../logic/drive_hints.dart';
import '../logic/navi_controller.dart';
import 'head_up_view.dart';

/// The head-up view for the navigation in [c].
Widget headUpViewOf(NaviController c, DriveHints hints) => HeadUpView(
      nav: c.nav,
      mode: c.engine!.route.mode,
      speed: c.speed,
      limit: c.limits.shownLimit,
      over: c.limits.over,
      brakeHint: hints.brakeHint,
      gpsLost: c.gpsLost,
      rerouting: c.rerouting,
      offline: c.rerouteFailed,
      showHint: !c.headUpHintSeen,
      onHintSeen: c.markHeadUpHintSeen,
      onClose: c.closeHeadUp,
    );
