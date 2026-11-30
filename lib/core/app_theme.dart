import 'package:flutter/material.dart';

/// Version-agnostic dark theme (avoids theme-data classes that changed
/// between Flutter releases).
class AppTheme {
  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF16A085),
        scaffoldBackgroundColor: const Color(0xFF0D121A),
      );
}
