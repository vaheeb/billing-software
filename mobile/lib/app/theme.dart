import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ─── Theme-mode state (persisted) ───────────────────────────────────
final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.dark;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_key);
    if (v == 'light') {
      state = ThemeMode.light;
    } else {
      state = ThemeMode.dark;
    }
  }

  Future<void> toggle() async {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, state == ThemeMode.dark ? 'dark' : 'light');
  }
}

/// ─── Vybix color tokens ─────────────────────────────────────────────
class VybixColors {
  // Brand
  static const primary = Color(0xFF6366F1);      // indigo-500
  static const primaryHover = Color(0xFF818CF8);
  static const accent = Color(0xFF22D3EE);       // cyan-400

  // Dark palette
  static const darkBg = Color(0xFF0A0B10);
  static const darkSurface = Color(0xFF12141C);
  static const darkSurface2 = Color(0xFF1A1D28);
  static const darkBorder = Color(0xFF242836);
  static const darkTextPrimary = Color(0xFFE7E9F0);
  static const darkTextMuted = Color(0xFF8A90A2);

  // Light palette
  static const lightBg = Color(0xFFF6F7FB);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurface2 = Color(0xFFF0F2F7);
  static const lightBorder = Color(0xFFE4E7EE);
  static const lightTextPrimary = Color(0xFF0F1220);
  static const lightTextMuted = Color(0xFF6B7180);
}

class VybixTheme {
  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final bg = isDark ? VybixColors.darkBg : VybixColors.lightBg;
    final surface = isDark ? VybixColors.darkSurface : VybixColors.lightSurface;
    final surface2 =
        isDark ? VybixColors.darkSurface2 : VybixColors.lightSurface2;
    final border = isDark ? VybixColors.darkBorder : VybixColors.lightBorder;
    final text = isDark ? VybixColors.darkTextPrimary : VybixColors.lightTextPrimary;
    final muted = isDark ? VybixColors.darkTextMuted : VybixColors.lightTextMuted;

    final scheme = ColorScheme(
      brightness: b,
      primary: VybixColors.primary,
      onPrimary: Colors.white,
      secondary: VybixColors.accent,
      onSecondary: Colors.black,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: surface2,
      surfaceContainer: surface2,
      outline: border,
      outlineVariant: border,
      error: const Color(0xFFEF4444),
      onError: Colors.white,
    );

    final base = isDark ? ThemeData.dark() : ThemeData.light();
    final textTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: text,
      displayColor: text,
    );

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: textTheme,
      visualDensity: VisualDensity.comfortable,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface2,
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VybixColors.primary, width: 1.5),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: VybixColors.primary,
          foregroundColor: Colors.white,
          // Height-only min; width is left to parent (full-width buttons wrap
          // themselves in SizedBox). Using Size.fromHeight here is DANGEROUS
          // because it sets width to infinity, which crashes the button
          // whenever it's used inside a Row without an explicit width parent.
          minimumSize: const Size(64, 44),
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: text),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      extensions: <ThemeExtension<dynamic>>[
        VybixPalette(
          bg: bg,
          surface: surface,
          surface2: surface2,
          border: border,
          muted: muted,
        ),
      ],
    );
  }
}

/// Theme extension so widgets can read custom tokens.
class VybixPalette extends ThemeExtension<VybixPalette> {
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color muted;

  const VybixPalette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.muted,
  });

  @override
  VybixPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? border,
    Color? muted,
  }) =>
      VybixPalette(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surface2: surface2 ?? this.surface2,
        border: border ?? this.border,
        muted: muted ?? this.muted,
      );

  @override
  VybixPalette lerp(ThemeExtension<VybixPalette>? other, double t) {
    if (other is! VybixPalette) return this;
    return VybixPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      border: Color.lerp(border, other.border, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
    );
  }
}

extension VybixPaletteX on BuildContext {
  VybixPalette get palette => Theme.of(this).extension<VybixPalette>()!;
}
