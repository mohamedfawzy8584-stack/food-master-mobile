import 'package:flutter/material.dart';

/// FOOD MASTER brand palette (same identity as the desktop build).
class C {
  static const navy = Color(0xFF172536);
  static const navyLight = Color(0xFF22354B);
  static const gold = Color(0xFFC6A15B);
  static const goldSoft = Color(0xFFF1E6CE);
  static const bg = Color(0xFFF4F6F8);
  static const white = Colors.white;
  static const green = Color(0xFF23845B);
  static const orange = Color(0xFFD98B28);
  static const red = Color(0xFFC74848);
  static const text = Color(0xFF202A35);
  static const muted = Color(0xFF687585);
  static const line = Color(0xFFE3E8EE);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.navy,
      primary: C.navy,
      secondary: C.gold,
      surface: C.white,
      error: C.red,
    ),
    fontFamily: 'Tajawal',
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: C.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      color: C.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.white,
      indicatorColor: C.goldSoft,
      height: 66,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontFamily: 'Tajawal', fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.gold, width: 1.6),
      ),
      labelStyle: const TextStyle(color: C.muted, fontSize: 13),
      hintStyle: const TextStyle(color: C.muted, fontSize: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.gold,
        foregroundColor: C.navy,
        minimumSize: const Size(0, 46),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.navy,
        minimumSize: const Size(0, 46),
        side: const BorderSide(color: C.line),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.navy,
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: C.bg,
      labelStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, color: C.text),
      side: const BorderSide(color: C.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 1, space: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.navy,
      contentTextStyle: TextStyle(fontFamily: 'Tajawal', color: Colors.white),
    ),
    textTheme: base.textTheme.apply(
      fontFamily: 'Tajawal',
      bodyColor: C.text,
      displayColor: C.text,
    ),
  );
}

const kTitleStyle = TextStyle(
  fontFamily: 'Tajawal',
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: C.text,
);

const kMutedStyle = TextStyle(
  fontFamily: 'Tajawal',
  fontSize: 12.5,
  color: C.muted,
);

const kMoneyStyle = TextStyle(
  fontFamily: 'Tajawal',
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: C.navy,
);
