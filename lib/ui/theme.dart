import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../settings/app_settings.dart';

bool appearanceIsLight(ThemeChoice choice, Brightness platform) {
  switch (choice) {
    case ThemeChoice.light:
      return true;
    case ThemeChoice.dark:
      return false;
    case ThemeChoice.system:
      return platform == Brightness.light;
  }
}

class Rg {
  static bool _light = false;
  static bool get isLight => _light;

  static void apply({required bool light}) {
    _light = light;
  }

  static Color get page => _light ? const Color(0xFFF3F5F8) : const Color(0xFF0B0D10);
  static Color get phone => _light ? const Color(0xFFFFFFFF) : const Color(0xFF0F1216);
  static Color get dial => _light ? const Color(0xFFEEF1F5) : const Color(0xFF08090B);
  static Color get track => _light ? const Color(0xFFDCE2EA) : const Color(0xFF181C22);
  static Color get elevated => _light ? const Color(0xFFF7F8FA) : const Color(0xFF14181F);
  static Color get text => _light ? const Color(0xFF14181F) : const Color(0xFFF4F6F8);
  static Color get muted => _light ? const Color(0xFF6B7380) : const Color(0xFF5B6472);
  static Color get subtle => _light ? const Color(0xFF4B5563) : const Color(0xFF8B939E);
  static Color get line => _light ? const Color(0xFFD5DBE3) : const Color(0xFF1E242C);
  static Color get ok => _light ? const Color(0xFF059669) : const Color(0xFF34D399);
  static Color get warn => _light ? const Color(0xFFD97706) : const Color(0xFFFBBF24);
  static Color get alert => _light ? const Color(0xFFDC2626) : const Color(0xFFF87171);
  static Color get cyan => _light ? const Color(0xFF0284C7) : const Color(0xFF38BDF8);
  static Color get dangerTrack => _light ? const Color(0xFFFECACA) : const Color(0xFF3A1E1E);
  static Color get tick => _light ? const Color(0xFF1F2937) : const Color(0xFFE7EBF0);
  static Color get tickDim => _light ? const Color(0xFFC5CDD6) : const Color(0xFF3A414C);
  static Color get label => _light ? const Color(0xFF4B5563) : const Color(0xFFC7CDD6);
  static Color get gpsOff => _light ? const Color(0xFFD1D5DB) : const Color(0xFF262E38);
}

void applySystemOverlay({required bool light}) {
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Rg.phone,
    systemNavigationBarIconBrightness: light ? Brightness.dark : Brightness.light,
  ));
}

TextTheme rgTextTheme() {
  final display = GoogleFonts.rajdhani();
  final body = GoogleFonts.notoSansTc();
  return TextTheme(
    displayLarge: display.copyWith(fontWeight: FontWeight.w700, color: Rg.text),
    displayMedium: display.copyWith(fontWeight: FontWeight.w700, color: Rg.text),
    headlineMedium: display.copyWith(fontWeight: FontWeight.w700, color: Rg.text),
    titleLarge: display.copyWith(fontWeight: FontWeight.w700, color: Rg.text),
    titleMedium: body.copyWith(fontWeight: FontWeight.w600, color: Rg.text),
    bodyLarge: body.copyWith(color: Rg.text),
    bodyMedium: body.copyWith(color: Rg.text),
    bodySmall: body.copyWith(color: Rg.subtle),
    labelSmall: body.copyWith(color: Rg.muted, letterSpacing: 1.2, fontSize: 10),
  );
}

ThemeData rgTheme({required bool light}) {
  Rg.apply(light: light);
  final text = rgTextTheme();
  final scheme = (light ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
    primary: Rg.cyan,
    onPrimary: Colors.white,
    secondary: Rg.cyan,
    onSecondary: Colors.white,
    surface: Rg.phone,
    onSurface: Rg.text,
    error: Rg.alert,
    onError: Colors.white,
    outline: Rg.line,
  );
  final thumb = WidgetStateProperty.resolveWith((Set<WidgetState> s) {
    if (s.contains(WidgetState.selected)) return Colors.white;
    return light ? Colors.white : const Color(0xFFC5CDD6);
  });
  final track = WidgetStateProperty.resolveWith((Set<WidgetState> s) {
    if (s.contains(WidgetState.selected)) return Rg.cyan;
    return light ? const Color(0xFFD5DBE3) : const Color(0xFF3A414C);
  });
  final outline = WidgetStateProperty.all(light ? const Color(0xFFC5CDD6) : const Color(0xFF3A414C));
  return ThemeData(
    brightness: light ? Brightness.light : Brightness.dark,
    scaffoldBackgroundColor: Rg.page,
    canvasColor: Rg.phone,
    colorScheme: scheme,
    textTheme: text,
    iconTheme: IconThemeData(color: Rg.text),
    dividerColor: Rg.line,
    appBarTheme: AppBarTheme(
      backgroundColor: Rg.phone,
      foregroundColor: Rg.text,
      elevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 20),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: thumb,
      trackColor: track,
      trackOutlineColor: outline,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return Rg.cyan;
        return light ? const Color(0xFF6B7380) : const Color(0xFF8B939E);
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return Rg.cyan;
        return Colors.transparent;
      }),
      checkColor: WidgetStateProperty.all(Colors.white),
      side: BorderSide(color: light ? const Color(0xFF6B7380) : const Color(0xFF8B939E)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Rg.cyan,
      thumbColor: Colors.white,
      inactiveTrackColor: light ? const Color(0xFFD5DBE3) : const Color(0xFF3A414C),
      overlayColor: Rg.cyan.withValues(alpha: 0.16),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Rg.text,
        backgroundColor: Rg.phone,
        side: BorderSide(color: Rg.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Rg.cyan),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Rg.subtle),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: TextStyle(color: Rg.text, fontSize: 14, fontWeight: FontWeight.w600),
    ),
    useMaterial3: true,
  );
}
