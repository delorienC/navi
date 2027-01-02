import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// The two looks of the app. Traffic
/// colours, signs and the banners are not part of it: they stay the same.
const darkSurface = Color(0xFF202124);
const darkRaised = Color(0xFF2D2F31);
const darkText = Color(0xFFE8EAED);
const darkTextSoft = Color(0xFFBDC1C6);
const darkOutline = Color(0xFF80868B);
const darkLine = Color(0xFF3C4043);

ThemeData lightTheme() => ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: routeBlue), useMaterial3: true);

ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: routeBlue, brightness: Brightness.dark).copyWith(
    surface: darkSurface,
    onSurface: darkText,
    onSurfaceVariant: darkTextSoft,
    outline: darkOutline,
    outlineVariant: darkLine,
    primary: const Color(0xFF8AB4F8),
    onPrimary: darkSurface,
    secondaryContainer: const Color(0xFF2F4A75),
    onSecondaryContainer: darkText,
    errorContainer: const Color(0xFF4A1F1C),
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: darkSurface,
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: darkSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: darkLine),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
  );
}

/// Light symbols in the system bars on dark, dark ones on light.
SystemUiOverlayStyle systemBarsFor(Brightness b) => b == Brightness.dark
    ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
    : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent);

/// Colours of the surfaces that follow the theme.
extension AppColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Panels, sheets, bars and the search field.
  Color get panelColor => isDark ? darkSurface : Colors.white;

  /// Rows and chips on a panel.
  Color get raisedColor => isDark ? darkRaised : const Color(0xFFF1F3F4);

  /// Main text on a panel.
  Color get textColor => isDark ? darkText : ink;

  /// Secondary text and symbols on a panel.
  Color get softTextColor => isDark ? darkTextSoft : neutralGrey;

  /// Green of the arrival time: lighter in the dark, to stay readable.
  Color get etaColor => isDark ? const Color(0xFF81C995) : navGreen;

  /// Words and edges of a button that deletes.
  Color get dangerColor => isDark ? const Color(0xFFF28B82) : hazardRed;

  /// Blue text on a panel (distance to a report).
  Color get linkColor => isDark ? const Color(0xFF8AB4F8) : routeBlue;

  /// Lines between rows.
  Color get lineColor => isDark ? darkLine : const Color(0xFFE8EAED);

  /// Thin top edge that sets a panel off from the map in the dark.
  BorderSide get panelEdge => isDark ? const BorderSide(color: darkLine) : BorderSide.none;
}
