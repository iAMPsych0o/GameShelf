import 'package:flutter/material.dart';

/// Paleta negro y morado (misma familia visual que ComicShelf, en rojo, y
/// Loop, en verde).
const brandPurple = Color(0xFF7C4DFF);
const _lightPurple = Color(0xFFB9A2FF);

/// Colores de estado (los mismos que Loop).
const statusGood = Color(0xFF0AAC23);
const statusWarning = Color(0xFFFBB315);

/// Dorado para el 100% y el primer lugar del top.
const gold = Color(0xFFFFC94D);
const silver = Color(0xFFC9CED6);
const bronze = Color(0xFFD9935B);

final appTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  scaffoldBackgroundColor: const Color(0xFF0A0A0A),
  colorScheme: const ColorScheme.dark(
    primary: brandPurple,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFF2E1A66),
    onPrimaryContainer: Colors.white,
    secondary: _lightPurple,
    onSecondary: Colors.black,
    secondaryContainer: Color(0xFF231A3D),
    onSecondaryContainer: Colors.white,
    tertiary: Color(0xFFE0A6FF),
    tertiaryContainer: Color(0xFF41205A),
    onTertiaryContainer: Colors.white,
    error: Color(0xFFFF6B6B),
    errorContainer: Color(0xFF5C1010),
    onErrorContainer: Colors.white,
    surface: Color(0xFF0A0A0A),
    onSurface: Color(0xFFF2F2F2),
    onSurfaceVariant: Color(0xFFA8A8A8),
    surfaceContainerLowest: Color(0xFF050505),
    surfaceContainerLow: Color(0xFF111111),
    surfaceContainer: Color(0xFF161616),
    surfaceContainerHigh: Color(0xFF1C1C1C),
    surfaceContainerHighest: Color(0xFF262626),
    outline: Color(0xFF4A4A4A),
    outlineVariant: Color(0xFF2C2C2C),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xFF000000),
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
  ),
  navigationRailTheme: const NavigationRailThemeData(
    backgroundColor: Color(0xFF000000),
    indicatorColor: brandPurple,
    selectedIconTheme: IconThemeData(color: Colors.white),
  ),
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: Color(0xFF000000),
    indicatorColor: brandPurple,
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(foregroundColor: _lightPurple),
  ),
  cardTheme: const CardThemeData(
    color: Color(0xFF161616),
    surfaceTintColor: Colors.transparent,
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: Color(0xFF161616),
    surfaceTintColor: Colors.transparent,
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
  ),
);
