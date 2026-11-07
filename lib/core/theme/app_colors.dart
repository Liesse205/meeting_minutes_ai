import 'package:flutter/material.dart';

/// Central colour palette for Meeting Minutes AI.
///
/// Every colour used by the interface should come from here (or from the
/// [ColorScheme] derived from it) so that the visual language stays consistent.
abstract final class AppColors {
  // Brand
  static const Color primary = Color(0xFF4F46E5);
  static const Color primaryDark = Color(0xFF4338CA);
  static const Color primaryLight = Color(0xFFE0E7FF);
  static const Color accent = Color(0xFF06B6D4);
  static const Color accentLight = Color(0xFFCFFAFE);

  // Surfaces
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F5F9);
  static const Color border = Color(0xFFE2E8F0);

  // Text
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF94A3B8);

  // Feedback
  static const Color success = Color(0xFF16A34A);
  static const Color successLight = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFDC2626);
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF2563EB);
  static const Color infoLight = Color(0xFFDBEAFE);

  /// Deterministic avatar colours so a member always gets the same tint.
  static const List<Color> avatarPalette = <Color>[
    Color(0xFF4F46E5),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF8B5CF6),
    Color(0xFF14B8A6),
    Color(0xFFEC4899),
  ];

  static Color avatarColorFor(String seed) {
    if (seed.isEmpty) return avatarPalette.first;
    final int hash = seed.codeUnits.fold<int>(
      0,
      (int a, int b) => (a * 31 + b) & 0x7fffffff,
    );
    return avatarPalette[hash % avatarPalette.length];
  }

  static LinearGradient get brandGradient => const LinearGradient(
    colors: <Color>[primary, Color(0xFF6366F1), accent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
