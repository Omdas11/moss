import 'package:flutter/material.dart';

/// Design tokens (Phase 2): spacing, radius and type scale.
abstract final class MossStyle {
  static const space4 = 4.0, space8 = 8.0, space12 = 12.0;
  static const space16 = 16.0, space24 = 24.0;
  static const inset = space16, gap = 2.0;

  static const radiusGrid = 0.0, radiusCard = 16.0, radiusSheet = 28.0;

  /// Legacy alias: card radius.
  static const radius = radiusCard;

  /// The viewer is always black, in every theme and mode.
  static const viewerBackground = Colors.black;

  static const title = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 22,
    fontWeight: FontWeight.w800,
  );
  static const section = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );
  static const body = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
  static const caption = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: .25,
  );
  static const wordmark = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 29,
    letterSpacing: -1.2,
    fontWeight: FontWeight.w800,
  );
}

/// One selectable theme with explicit light/dark background + accent tokens.
class MossThemeDef {
  const MossThemeDef({
    required this.id,
    required this.name,
    required this.lightBackground,
    required this.lightAccent,
    required this.darkBackground,
    required this.darkAccent,
  });

  final String id;
  final String name;
  final Color lightBackground;
  final Color lightAccent;
  final Color darkBackground;
  final Color darkAccent;

  Color background(Brightness b) =>
      b == Brightness.dark ? darkBackground : lightBackground;
  Color accent(Brightness b) =>
      b == Brightness.dark ? darkAccent : lightAccent;

  /// Preview swatches (accent per brightness).
  Color get swatchLight => lightAccent;
  Color get swatchDark => darkAccent;
}

class MossThemes {
  static const List<MossThemeDef> all = [
    MossThemeDef(
      id: 'emerald',
      name: 'Moss',
      lightBackground: Color(0xFFF8FAF7),
      lightAccent: Color(0xFF1B6B4A),
      darkBackground: Color(0xFF101412),
      darkAccent: Color(0xFF7FD6A8),
    ),
    MossThemeDef(
      id: 'stone',
      name: 'Stone',
      lightBackground: Color(0xFFFAFAFA),
      lightAccent: Color(0xFF455A64),
      darkBackground: Color(0xFF121212),
      darkAccent: Color(0xFFB0BEC5),
    ),
    MossThemeDef(
      id: 'midnight',
      name: 'Ocean',
      lightBackground: Color(0xFFF8FAFD),
      lightAccent: Color(0xFF1F5FAD),
      darkBackground: Color(0xFF0F131A),
      darkAccent: Color(0xFF9EC5FF),
    ),
    MossThemeDef(
      id: 'dusk',
      name: 'Dusk',
      lightBackground: Color(0xFFFBF9FD),
      lightAccent: Color(0xFF6A4C9C),
      darkBackground: Color(0xFF141218),
      darkAccent: Color(0xFFCDB4F5),
    ),
    MossThemeDef(
      id: 'sand',
      name: 'Sand',
      lightBackground: Color(0xFFFCF9F4),
      lightAccent: Color(0xFF8A5A2B),
      darkBackground: Color(0xFF17130F),
      darkAccent: Color(0xFFE6BE8A),
    ),
  ];

  /// Saved ids from earlier versions that no longer exist as themes.
  static String migrateId(String id) => switch (id) {
        'forest' || 'meadow' => 'emerald',
        _ => all.any((t) => t.id == id) ? id : 'emerald',
      };

  static MossThemeDef byId(String id) =>
      all.firstWhere((t) => t.id == migrateId(id));

  /// WCAG contrast ratio between two colours (1..21).
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  static ThemeData themeFor(
    MossThemeDef def, {
    required Brightness brightness,
    bool pureBlack = false,
  }) {
    final dark = brightness == Brightness.dark;
    final accent = def.accent(brightness);
    // Pure black only ever applies to dark; light ignores it.
    final background =
        dark && pureBlack ? Colors.black : def.background(brightness);
    // Primary text: near-black in light, near-white in dark. Both clear
    // 4.5:1 on every theme background (verified in phase2_test).
    final onBackground =
        dark ? const Color(0xFFF2F4F2) : const Color(0xFF161A17);
    final onAccent = contrastRatio(accent, Colors.white) >=
            contrastRatio(accent, Colors.black)
        ? Colors.white
        : Colors.black;

    Color blend(Color over, double alpha) =>
        Color.alphaBlend(over.withValues(alpha: alpha), background);

    final card = dark && pureBlack
        ? const Color(0xFF121212)
        : dark
            ? blend(onBackground, 0.06)
            : Colors.white;

    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    ).copyWith(
      primary: accent,
      onPrimary: onAccent,
      surface: background,
      onSurface: onBackground,
      surfaceContainerLowest: background,
      surfaceContainerLow: card,
      surfaceContainer: blend(onBackground, dark ? 0.08 : 0.04),
      surfaceContainerHigh: blend(onBackground, dark ? 0.12 : 0.07),
      surfaceContainerHighest: blend(onBackground, dark ? 0.16 : 0.10),
      primaryContainer: blend(accent, dark ? 0.28 : 0.16),
      onPrimaryContainer: dark ? accent : onBackground,
    );

    final base = dark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final text = base.textTheme
        .copyWith(
          displayLarge: base.textTheme.displayLarge?.copyWith(
            fontSize: 36,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          displayMedium: base.textTheme.displayMedium?.copyWith(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.25,
          ),
          // Title 22/800, section 16/700, body 14/500, caption 12/500.
          titleLarge: MossStyle.title,
          titleMedium: MossStyle.section,
          titleSmall: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
          bodyMedium: MossStyle.body.copyWith(height: 1.45),
          bodySmall: MossStyle.caption,
          labelLarge: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          labelMedium: MossStyle.caption,
          labelSmall: MossStyle.caption,
        )
        .apply(fontFamily: 'Manrope', bodyColor: onBackground,
            displayColor: onBackground);

    return base.copyWith(
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusCard),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusCard),
          borderSide: BorderSide(color: scheme.primary),
        ),
      ),
      colorScheme: scheme,
      textTheme: text,
      // Transparent: the per-theme Moss background (MossBackdrop) sits
      // behind every screen; cards/sheets keep opaque surfaces.
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: background,
      cardColor: card,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        titleTextStyle: MossStyle.title.copyWith(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusCard),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(MossStyle.radiusSheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusSheet),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusCard),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: background,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(fontSize: 12, fontWeight: FontWeight.w700);
          }
          return MossStyle.caption;
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MossStyle.radiusCard),
        ),
        side: BorderSide.none,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
        space: 1,
      ),
    );
  }
}


/// Bundled background artwork per theme id (2.4.1). Original generated
/// variations; the watermarked reference image was never bundled. Stone is
/// a desaturated grey-green derivative of the emerald artwork.
String mossBackgroundAsset(String themeId) => switch (themeId) {
  'stone' => 'assets/backgrounds/moss-bg-stone.webp',
  'ocean' => 'assets/backgrounds/moss-bg-ocean.webp',
  'dusk' => 'assets/backgrounds/moss-bg-dusk.webp',
  'sand' => 'assets/backgrounds/moss-bg-sand.webp',
  _ => 'assets/backgrounds/moss-bg-emerald.webp',
};
