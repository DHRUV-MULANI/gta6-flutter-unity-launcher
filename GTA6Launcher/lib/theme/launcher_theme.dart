import 'package:flutter/material.dart';

/// Neutral export palette.
///
/// This is deliberately not the source app's theme. A derived app should change
/// these values (or override them from Firestore) before release.
abstract final class LauncherTheme {
  static const Color primary = Color(0xFF6D5EF7);
  static const Color secondary = Color(0xFF00C2A8);
  static const Color surface = Color(0xFFF7F6FF);

  static const Color ink = Color(0xFF1C1740);
  static const Color darkStart = Color(0xFF241C4A);
  static const Color darkMid = Color(0xFF3C2E86);
  static const Color darkEnd = Color(0xFF12102A);

  static const Color card = Color(0xFF2A2258);
  static const Color cardSoft = Color(0xFF332A66);
  static const Color onDark = Color(0xFFF2F0FF);
  static const Color mutedOnDark = Color(0xFFCFC9F5);
  static const Color hintOnDark = Color(0xFFBDB7E8);

  static const Color success = Color(0xFF3ED598);
  static const Color danger = Color(0xFFFF6B7A);
}
