import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The settings people choose, kept on disk. Call [load] before the first
/// frame. Widgets listen for changes.
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  static const _keyThemeMode = 'themeMode';
  static const _keyLanguage = 'language';
  static const _keyHasShownRatePrompt = 'hasShownRatePrompt';

  /// System (follow the phone/PC setting), or a manual override.
  ThemeMode themeMode = ThemeMode.system;

  /// Language code, or null to follow the device.
  String? language;

  /// True once a Play Store review has been requested - it happens once,
  /// after the first merged backup is saved, and is never repeated. Also true
  /// for anyone who saw the rate dialog that versions 0.3.0 and 0.4.0 used.
  bool hasShownRatePrompt = false;

  bool _loaded = false;
  SharedPreferences? _prefs;

  /// Loads persisted values from disk. Safe to call multiple times; only
  /// hits disk once. Call this in `main()` before `runApp`.
  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    themeMode = ThemeMode.values.asNameMap()[prefs.getString(_keyThemeMode)] ??
        ThemeMode.system;
    language = prefs.getString(_keyLanguage);
    hasShownRatePrompt = prefs.getBool(_keyHasShownRatePrompt) ?? false;
    _loaded = true;
  }

  /// Persists the current values. Fire-and-forget is fine - if this hasn't
  /// completed by the time the app closes, the setting simply reverts to
  /// its previous saved value on next launch (never crashes or blocks UI).
  Future<void> save() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, themeMode.name);
    if (language case final code?) {
      await prefs.setString(_keyLanguage, code);
    } else {
      await prefs.remove(_keyLanguage);
    }
    await prefs.setBool(_keyHasShownRatePrompt, hasShownRatePrompt);
  }

  /// Marks the review request as made and persists it immediately - called
  /// just before asking Google Play, so it can never be made twice even if
  /// the app is closed while the card is on screen.
  Future<void> markRatePromptShown() async {
    if (hasShownRatePrompt) return;
    hasShownRatePrompt = true;
    await save();
  }

  /// Sets and persists the theme mode, notifying listeners (i.e. rebuilding
  /// the app's `MaterialApp`) immediately.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    await save();
  }

  /// Like [setThemeMode], for the language.
  Future<void> setLanguage(String? code) async {
    if (language == code) return;
    language = code;
    notifyListeners();
    await save();
  }
}
