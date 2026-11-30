import 'package:shared_preferences/shared_preferences.dart';

/// Small persistence layer for the handful of things that must survive a
/// restart. Backed by shared_preferences, so it works unchanged on every
/// platform the app is later built for.
class SettingsStore {
  static const _volumeKey = 'player.volume';
  static const _darkModeKey = 'ui.darkMode';
  static const _themeModeKey = 'ui.themeMode';
  static const _showLyricsKey = 'ui.showLyrics';
  static const _recentAlbumsKey = 'library.recentAlbums';
  static const _addedFoldersKey = 'library.addedFolders';
  static const _disabledFoldersKey = 'library.disabledFolders';
  static const _removedDefaultFoldersKey = 'library.removedDefaultFolders';

  final SharedPreferences _prefs;

  SettingsStore(this._prefs);

  static Future<SettingsStore> open() async =>
      SettingsStore(await SharedPreferences.getInstance());

  /// Playback volume, 0.0-1.0. Defaults to a comfortable 70% on first run.
  double get volume {
    final v = _prefs.getDouble(_volumeKey);
    if (v == null) return 0.7;
    return v.clamp(0.0, 1.0);
  }

  Future<void> setVolume(double value) =>
      _prefs.setDouble(_volumeKey, value.clamp(0.0, 1.0));

  /// 'light', 'dark' or 'system'. Before Auto existed only a dark/light
  /// flag was stored; that choice carries over until a new one is made.
  String get themeMode {
    final stored = _prefs.getString(_themeModeKey);
    if (stored == 'light' || stored == 'dark' || stored == 'system') {
      return stored!;
    }
    return (_prefs.getBool(_darkModeKey) ?? true) ? 'dark' : 'light';
  }

  Future<void> setThemeMode(String value) =>
      _prefs.setString(_themeModeKey, value);

  /// Whether Now Playing lists the lyrics in place of the queue.
  bool get showLyrics => _prefs.getBool(_showLyricsKey) ?? false;

  Future<void> setShowLyrics(bool value) =>
      _prefs.setBool(_showLyricsKey, value);

  /// Album keys, most recently played first, for Home's "Jump back in".
  List<String> get recentAlbums =>
      _prefs.getStringList(_recentAlbumsKey) ?? const [];

  Future<void> setRecentAlbums(List<String> keys) =>
      _prefs.setStringList(_recentAlbumsKey, keys);

  /// Folders added to the library from the sidebar, each a JSON object with
  /// its `path` and, on macOS, the `bookmark` that reopens it after a
  /// restart.
  List<String> get addedFolders =>
      _prefs.getStringList(_addedFoldersKey) ?? const [];

  Future<void> setAddedFolders(List<String> folders) =>
      _prefs.setStringList(_addedFoldersKey, folders);

  /// Library folders (default or added) currently muted/excluded from scans.
  List<String> get disabledFolders =>
      _prefs.getStringList(_disabledFoldersKey) ?? const [];

  Future<void> setDisabledFolders(List<String> folders) =>
      _prefs.setStringList(_disabledFoldersKey, folders);

  /// Platform default folders the user explicitly removed from the library.
  List<String> get removedDefaultFolders =>
      _prefs.getStringList(_removedDefaultFoldersKey) ?? const [];

  Future<void> setRemovedDefaultFolders(List<String> folders) =>
      _prefs.setStringList(_removedDefaultFoldersKey, folders);

  // Repeat mode is deliberately NOT persisted: the app always starts on
  // repeat-list, per the app's default-playback behaviour.
}
