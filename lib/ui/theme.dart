import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class Rg {
  static const page = Color(0xFF0B0D10);
  static const phone = Color(0xFF0F1216);
  static const dial = Color(0xFF08090B);
  static const track = Color(0xFF181C22);
  static const elevated = Color(0xFF14181F);
  static const text = Color(0xFFF4F6F8);
  static const muted = Color(0xFF5B6472);
  static const subtle = Color(0xFF8B939E);
  static const line = Color(0xFF1E242C);
  static const ok = Color(0xFF34D399);
  static const warn = Color(0xFFFBBF24);
  static const alert = Color(0xFFF87171);
  static const cyan = Color(0xFF38BDF8);
  static const dangerTrack = Color(0xFF3A1E1E);
  static const tick = Color(0xFFE7EBF0);
  static const tickDim = Color(0xFF3A414C);
  static const label = Color(0xFFC7CDD6);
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

ThemeData rgTheme() {
  final text = rgTextTheme();
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Rg.page,
    colorScheme: const ColorScheme.dark(
      surface: Rg.phone,
      primary: Rg.cyan,
      onPrimary: Rg.page,
      error: Rg.alert,
    ),
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Rg.phone,
      foregroundColor: Rg.text,
      elevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 20),
    ),
    useMaterial3: true,
  );
}
