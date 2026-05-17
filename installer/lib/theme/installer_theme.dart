import 'package:flutter/material.dart';

/// ─── Vybix-aligned palette (mirrors the main POS app) ─────────
class VybixColors {
  static const primary = Color(0xFF6366F1); // indigo
  static const accent = Color(0xFFEC4899); // magenta-pink
  static const accent2 = Color(0xFF8B5CF6); // purple
  static const cyan = Color(0xFF06B6D4);
  static const emerald = Color(0xFF10B981);
  static const amber = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  static const bg = Color(0xFF0B1020); // deep night
  static const bgSoft = Color(0xFF111733);
  static const surface = Color(0xFF1A2243);
  static const surface2 = Color(0xFF222C53);
  static const border = Color(0x33FFFFFF);
  static const text = Color(0xFFE9EDFB);
  static const muted = Color(0xFF8A93B5);
}

const kInstallerWidth = 920.0;
const kInstallerHeight = 600.0;

/// The single hero gradient used across the installer (welcome banner,
/// total banner, primary buttons).
const kPrimaryGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    VybixColors.primary,
    VybixColors.accent2,
    VybixColors.accent,
  ],
);

/// A subtler gradient for surfaces and decorative orbs.
const kSurfaceGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF131A36), Color(0xFF0B1020)],
);

ThemeData buildInstallerTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: VybixColors.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: VybixColors.primary,
      secondary: VybixColors.accent,
      surface: VybixColors.surface,
      onSurface: VybixColors.text,
      error: VybixColors.danger,
    ),
    textTheme: base.textTheme
        .apply(
          bodyColor: VybixColors.text,
          displayColor: VybixColors.text,
          fontFamily: 'Segoe UI',
        ),
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.adaptivePlatformDensity,
  );
}
