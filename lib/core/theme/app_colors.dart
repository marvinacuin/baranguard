import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color primary = Color(0xFF315C4B);
  static const Color primaryDark = Color(0xFF174A32);
  static const Color primaryContainer = Color(0xFFDDEBE3);
  static const Color secondary = Color(0xFF638778);

  static const Color background = Color(0xFFF7F9F6);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color subtleSurface = Color(0xFFEEF2F0);
  static const Color border = Color(0xFFD6DEDA);

  static const Color primaryText = Color(0xFF1D2924);
  static const Color secondaryText = Color(0xFF65716C);

  static const Color pending = Color(0xFFB86B00);
  static const Color pendingText = Color(0xFF995500);
  static const Color inProgress = Color(0xFF1E63B5);
  static const Color resolved = Color(0xFF2E7D32);
  // Preserve the original Resolved badge text independently of brand colors.
  static const Color resolvedText = Color(0xFF256D46);
  static const Color error = Color(0xFFB3261E);

  static Color statusText(Color color) => color == pending
      ? pendingText
      : color == resolved
      ? resolvedText
      : color;
}
