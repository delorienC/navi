import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'logic/map_view.dart';
import 'screens/map_screen.dart';
import 'services/storage_service.dart';
import 'widgets/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NaviApp());
}

ThemeMode themeModeOf(Appearance a) => switch (a) {
      Appearance.light => ThemeMode.light,
      Appearance.dark => ThemeMode.dark,
      Appearance.system => ThemeMode.system,
    };

class NaviApp extends StatefulWidget {
  const NaviApp({super.key});

  @override
  State<NaviApp> createState() => _NaviAppState();
}

class _NaviAppState extends State<NaviApp> {
  /// The chosen appearance; the map screen changes it when the driver does.
  final _appearance = ValueNotifier(Appearance.system);

  @override
  void initState() {
    super.initState();
    // Read at once, so a dark phone does not flash light at the start.
    StorageService().mapView().then((v) {
      if (mounted) _appearance.value = v.appearance;
    });
  }

  @override
  void dispose() {
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Appearance>(
      valueListenable: _appearance,
      builder: (context, appearance, _) => MaterialApp(
        title: 'Navi',
        debugShowCheckedModeBanner: false,
        theme: lightTheme(),
        darkTheme: darkTheme(),
        themeMode: themeModeOf(appearance),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBarsFor(Theme.of(context).brightness),
          child: child!,
        ),
        home: MapScreen(appearance: _appearance),
      ),
    );
  }
}
