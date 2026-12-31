import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 本机外观偏好存储；只存主题，不存任何凭据。
abstract class ThemeStore {
  static const String key = 'kore.theme.v1';

  Future<ThemeMode?> load();
  Future<void> save(ThemeMode mode);
}

class SharedPrefsThemeStore implements ThemeStore {
  final SharedPreferences _prefs;

  SharedPrefsThemeStore(this._prefs);

  @override
  Future<ThemeMode?> load() async {
    switch (_prefs.getString(ThemeStore.key)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return null;
    }
  }

  @override
  Future<void> save(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(ThemeStore.key, value);
  }
}

class MemoryThemeStore implements ThemeStore {
  ThemeMode? _mode;

  MemoryThemeStore({ThemeMode? initial}) : _mode = initial;

  @override
  Future<ThemeMode?> load() async => _mode;

  @override
  Future<void> save(ThemeMode mode) async => _mode = mode;
}
