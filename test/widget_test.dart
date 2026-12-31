import 'package:shared_preferences/shared_preferences.dart';
// Moss smoke tests: the app boots to the Photos tab without crashing.
// Note: on a device without photo permission it shows the permission prompt;
// in tests (no permission) the app still builds the shell.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moss/main.dart';
import 'package:moss/theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('Moss boots with four-tab navigation and permission prompt', (
    tester,
  ) async {
    await tester.pumpWidget(const MossApp());
    await tester.pump();
    // Settings lives in the toolbar.
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    // No photo permission in tests -> permission prompt.
    expect(find.text('Moss needs access to your photos'), findsOneWidget);
  });

  testWidgets('Settings shows theme picker', (tester) async {
    await tester.pumpWidget(const MossApp());
    await tester.pump();
    await tester.tap(find.byTooltip('Settings'));
    // No pumpAndSettle: the Profile screen shows an indeterminate
    // "scanning sizes" spinner while sizes are incomplete.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Stone'), findsOneWidget);
    // Version lives under About at the end of Settings (Phase 4 order).
    expect(find.text('Library'), findsOneWidget);
  });

  test('Five themes, each resolvable to light and dark', () {
    expect(MossThemes.all.length, 5);
    for (final def in MossThemes.all) {
      expect(MossThemes.byId(def.id), def);
      final light = MossThemes.themeFor(def, brightness: Brightness.light);
      final dark = MossThemes.themeFor(def, brightness: Brightness.dark);
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
    }
    expect(MossThemes.byId('nope').id, 'emerald');
  });
}
