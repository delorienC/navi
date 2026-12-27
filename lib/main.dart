import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'logic/day_night.dart';
import 'logic/map_view.dart';
import 'screens/map_screen.dart';
import 'services/storage_service.dart';
import 'texts_screen.dart';
import 'widgets/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NaviApp());
}

ThemeMode themeModeOf(Appearance a, {bool darkMap = false}) => switch (a) {
      Appearance.light => ThemeMode.light,
      Appearance.dark => ThemeMode.dark,
      Appearance.system => darkMap ? ThemeMode.dark : ThemeMode.system,
    };

class NaviApp extends StatefulWidget {
  const NaviApp({super.key});

  @override
  State<NaviApp> createState() => _NaviAppState();
}

class _NaviAppState extends State<NaviApp> {
  /// The chosen appearance; the map screen changes it when the driver does.
  final _appearance = ValueNotifier(Appearance.system);
  final _night = DayNight();

  @override
  void initState() {
    super.initState();
    // Read at once, so a dark phone does not flash light at the start.
    StorageService().mapView().then((v) {
      if (!mounted) return;
      _appearance.value = v.appearance;
      _night.choice = v.night;
    });
  }

  @override
  void dispose() {
    _appearance.dispose();
    _night.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_appearance, _night]),
      builder: (context, _) => MaterialApp(
        title: ScreenTexts.appName,
        debugShowCheckedModeBanner: false,
        theme: lightTheme(),
        darkTheme: darkTheme(),
        themeMode: themeModeOf(_appearance.value, darkMap: _night.value),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBarsFor(Theme.of(context).brightness),
          child: child!,
        ),
        home: MapScreen(appearance: _appearance, night: _night),
      ),
    );
  }
}
