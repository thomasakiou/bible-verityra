import 'package:flutter/material.dart';

class VerityraTheme {
  static const Color navy = Color(0xFF1B2A4A);
  static const Color gold = Color(0xFFC89B3C);
  static const Color cream = Color(0xFFFAF7F2);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color darkBg = Color(0xFF111827);
  static const Color cardDark = Color(0xFF1F2937);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: navy,
      primary: navy,
      secondary: gold,
      surface: cream,
    ),
    scaffoldBackgroundColor: cream,
    cardTheme: CardThemeData(
      color: cardLight,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
    ),
  );

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: navy,
      brightness: Brightness.dark,
      primary: gold,
      secondary: gold,
      surface: darkBg,
    ),
    scaffoldBackgroundColor: darkBg,
    cardTheme: CardThemeData(
      color: cardDark,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: cardDark,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
    ),
  );
}
