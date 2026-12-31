import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';

enum MossThemeMode { system, light, dark }

extension MossThemeModeLabel on MossThemeMode {
  String get label => switch (this) {
        MossThemeMode.system => 'System',
        MossThemeMode.light => 'Light',
        MossThemeMode.dark => 'Dark',
      };
}

class ThemeProvider extends ChangeNotifier {
  static const _modeKey = 'moss_theme_mode';
  static const _themeKey = 'moss_theme_id';
  static const _pureBlackKey = 'moss_pure_black';
  static const _backgroundKey = 'moss_background';

  MossThemeMode _mode = MossThemeMode.system;
  String _themeId = MossThemes.all.first.id;
  bool _pureBlack = false;
  bool _mossBackground = true;

  MossThemeMode get mode => _mode;
  String get themeId => _themeId;
  bool get pureBlack => _pureBlack;
  bool get mossBackground => _mossBackground;
  MossThemeDef get themeDef => MossThemes.byId(_themeId);

  ThemeData resolve(Brightness platform) {
    final dark = switch (_mode) {
      MossThemeMode.light => false,
      MossThemeMode.dark => true,
      MossThemeMode.system => platform == Brightness.dark,
    };
    return MossThemes.themeFor(
      themeDef,
      brightness: dark ? Brightness.dark : Brightness.light,
      // Pure black is a Dark-only switch; light ignores it.
      pureBlack: dark && _pureBlack,
    );
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawMode = prefs.getString(_modeKey) ??
        prefs.getString('moss_theme'); // v1.0 key — migrate once
    _pureBlack = prefs.getBool(_pureBlackKey) ?? false;
    _mossBackground = prefs.getBool(_backgroundKey) ?? true;
    if (rawMode == 'amoled') {
      // Earlier versions had AMOLED as a fourth mode; it is now the
      // Pure black switch under Dark.
      _mode = MossThemeMode.dark;
      _pureBlack = true;
      await prefs.setString(_modeKey, _mode.name);
      await prefs.setBool(_pureBlackKey, true);
    } else if (rawMode != null) {
      _mode = MossThemeMode.values.firstWhere(
        (m) => m.name == rawMode,
        orElse: () => MossThemeMode.system,
      );
    }
    final rawTheme = prefs.getString(_themeKey);
    if (rawTheme != null) {
      // forest/meadow map to emerald; unknown ids fall back to emerald.
      _themeId = MossThemes.migrateId(rawTheme);
      if (_themeId != rawTheme) {
        await prefs.setString(_themeKey, _themeId);
      }
    }
    notifyListeners();
  }

  Future<void> setMode(MossThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, mode.name);
  }

  Future<void> setPureBlack(bool value) async {
    _pureBlack = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_pureBlackKey, value);
  }

  Future<void> setMossBackground(bool value) async {
    _mossBackground = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundKey, value);
  }

  Future<void> setTheme(String id) async {
    _themeId = MossThemes.migrateId(id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, _themeId);
  }

  Future<void> cycle() async {
    final next = MossThemeMode.values[
        (_mode.index + 1) % MossThemeMode.values.length];
    await setMode(next);
  }
}
