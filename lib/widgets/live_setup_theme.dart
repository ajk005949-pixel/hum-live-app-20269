import 'package:flutter/material.dart';

/// Shared colors for the six-file Go Live setup feature.
abstract final class LiveSetupTheme {
  static const background = Color(0xFF171321);
  static const surface = Color(0xFF211B2D);
  static const panel = Color(0xFF292336);
  static const accent = Color(0xFFEA4CCB);
  static const gradient = LinearGradient(
    colors: [Color(0xFFEA4CCB), Color(0xFF7957F5), Color(0xFF32BDF3)],
  );
}
