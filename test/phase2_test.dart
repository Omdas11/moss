// Phase 2 themes: explicit tokens, id migration, contrast, pure black,
// viewer always black, type scale.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moss/providers/theme_provider.dart';
import 'package:moss/theme.dart';

void main() {
  test('five themes with the brief token colours', () {
    expect(MossThemes.all.map((t) => t.id),
        ['emerald', 'stone', 'midnight', 'dusk', 'sand']);
    final moss = MossThemes.byId('emerald');
    expect(moss.lightBackground, const Color(0xFFF8FAF7));
    expect(moss.lightAccent, const Color(0xFF1B6B4A));
    expect(moss.darkBackground, const Color(0xFF101412));
    expect(moss.darkAccent, const Color(0xFF7FD6A8));
    // No theme keeps the old green-tinted light background.
    for (final def in MossThemes.all) {
      expect(def.lightBackground, isNot(const Color(0xFFF6F8F5)));
    }
  });

  test('saved forest/meadow ids migrate to emerald', () {
    expect(MossThemes.migrateId('forest'), 'emerald');
    expect(MossThemes.migrateId('meadow'), 'emerald');
    expect(MossThemes.migrateId('stone'), 'stone');
    expect(MossThemes.migrateId('nope'), 'emerald');
    expect(MossThemes.byId('forest').id, 'emerald');
  });

  test('provider load migrates theme id and amoled mode', () async {
    SharedPreferences.setMockInitialValues({
      'moss_theme_id': 'meadow',
      'moss_theme_mode': 'amoled',
    });
    final provider = ThemeProvider();
    await provider.load();
    expect(provider.themeId, 'emerald');
    expect(provider.mode, MossThemeMode.dark);
    expect(provider.pureBlack, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('moss_theme_id'), 'emerald');
    expect(prefs.getString('moss_theme_mode'), 'dark');
    expect(prefs.getBool('moss_pure_black'), isTrue);
  });

  test('primary text and accent contrast at least 4.5 in both modes', () {
    for (final def in MossThemes.all) {
      for (final brightness in Brightness.values) {
        final theme = MossThemes.themeFor(def, brightness: brightness);
        // Scaffold is transparent: per-theme artwork + scrim sits behind
        // every screen (2.4.1). Contrast is checked against the theme
        // background token the scrim is built from.
        expect(theme.scaffoldBackgroundColor, Colors.transparent);
        final bg = def.background(brightness);
        expect(theme.colorScheme.surface, bg, reason: def.id);
        expect(
          MossThemes.contrastRatio(theme.colorScheme.onSurface, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${def.id} text $brightness',
        );
        expect(
          MossThemes.contrastRatio(theme.colorScheme.primary, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${def.id} accent $brightness',
        );
        expect(
          MossThemes.contrastRatio(
              theme.colorScheme.onPrimary, theme.colorScheme.primary),
          greaterThanOrEqualTo(4.5),
          reason: '${def.id} onPrimary $brightness',
        );
      }
    }
  });

  test('pure black only affects dark', () {
    final def = MossThemes.all.first;
    final light = MossThemes.themeFor(def,
        brightness: Brightness.light, pureBlack: true);
    expect(light.colorScheme.surface, def.lightBackground);
    final dark = MossThemes.themeFor(def,
        brightness: Brightness.dark, pureBlack: true);
    expect(dark.colorScheme.surface, Colors.black);
    final darkPlain = MossThemes.themeFor(def, brightness: Brightness.dark);
    expect(darkPlain.colorScheme.surface, def.darkBackground);
  });

  test('viewer background is always black', () {
    expect(MossStyle.viewerBackground, Colors.black);
  });

  test('type scale and radius tokens', () {
    final theme =
        MossThemes.themeFor(MossThemes.all.first, brightness: Brightness.light);
    expect(theme.textTheme.titleLarge!.fontSize, 22);
    expect(theme.textTheme.titleLarge!.fontWeight, FontWeight.w800);
    expect(theme.textTheme.titleMedium!.fontSize, 16);
    expect(theme.textTheme.titleMedium!.fontWeight, FontWeight.w700);
    expect(theme.textTheme.bodyMedium!.fontSize, 14);
    expect(theme.textTheme.bodyMedium!.fontWeight, FontWeight.w500);
    expect(theme.textTheme.bodySmall!.fontSize, 12);
    expect(theme.textTheme.bodySmall!.fontWeight, FontWeight.w500);
    expect(theme.textTheme.bodyMedium!.fontFamily, 'Manrope');
    expect(MossStyle.radiusGrid, 0);
    expect(MossStyle.radiusCard, 16);
    expect(MossStyle.radiusSheet, 28);
    expect(
      [MossStyle.space4, MossStyle.space8, MossStyle.space12,
       MossStyle.space16, MossStyle.space24],
      [4, 8, 12, 16, 24],
    );
  });
}
