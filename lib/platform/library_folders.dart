import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/library/library_model.dart';
import 'library_source.dart';
import 'settings_store.dart';

/// What happened when the user picked a folder to add.
enum AddFolderResult { added, cancelled, alreadyIncluded, failed }

/// One folder shown in the sidebar and the Manage Folders dialog.
class LibraryFolderEntry {
  final String path;
  final bool isDefault;
  final bool enabled;

  const LibraryFolderEntry({
    required this.path,
    required this.isDefault,
    required this.enabled,
  });
}

/// The folders the library is read from: the platform defaults, plus any the
/// user adds from the sidebar or Manage Folders dialog, kept across restarts.
///
/// Users can add folders, toggle any folder active/muted, remove any folder
/// (including defaults, which can be restored later), rescan, and reveal a
/// folder in the system file manager.
///
/// macOS only lets a sandboxed app read a folder the user picked for as long
/// as it keeps a security-scoped bookmark to it, opened again at every
/// launch; the native side (`FolderAccess` in the runner) makes and opens
/// those. Elsewhere the path alone is enough.
///
/// On Android the library comes from the system's media index rather than
/// folders, so there is nothing to add and [supported] is false.
class LibraryFolders extends ChangeNotifier {
  static const _channel = MethodChannel(
    'com.jinwei.custom_music_player/folders',
  );

  final SettingsStore _settings;
  final DirectoryLibrarySource? _source;
  final LibraryModel _library;

  /// Picks a folder; replaceable in tests, where there is no system picker.
  final Future<String?> Function() _pick;

  /// Opens a folder in the system file manager; replaceable in tests.
  final Future<bool> Function(String path) _reveal;

  List<({String path, String? bookmark})> _added = [];
  Set<String> _disabled = {};
  Set<String> _removedDefaults = {};

  LibraryFolders(
    this._settings,
    this._source,
    this._library, {
    Future<String?> Function()? pick,
    Future<bool> Function(String path)? reveal,
  }) : _pick = pick ?? _systemPicker,
       _reveal = reveal ?? _systemReveal;

  static Future<String?> _systemPicker() =>
      getDirectoryPath(confirmButtonText: 'Add folder');

  static Future<bool> _systemReveal(String path) async {
    try {
      if (Platform.isMacOS) {
        final r = await Process.run('open', [path]);
        return r.exitCode == 0;
      } else if (Platform.isWindows) {
        final r = await Process.run('explorer', [path]);
        return r.exitCode == 0;
      } else if (Platform.isLinux) {
        final r = await Process.run('xdg-open', [path]);
        return r.exitCode == 0;
      }
      return false;
    } on ProcessException catch (e) {
      debugPrint('Could not open $path: $e');
      return false;
    }
  }

  /// A folder as people write it, with the user's home folder as `~`. The
  /// home folder is matched by shape rather than read from the environment:
  /// a sandboxed Mac app's HOME is its container, not the user's folder.
  static String shortPath(String path) => path.replaceFirst(
    RegExp(r'^(/Users/[^/]+|/home/[^/]+|[A-Za-z]:\\Users\\[^\\]+)'),
    '~',
  );

  static String _norm(String p) =>
      p.endsWith(Platform.pathSeparator) && p.length > 1
      ? p.substring(0, p.length - 1)
      : p;

  bool get supported => _source != null;

  /// All platform default folders, including any the user removed.
  List<String> get allDefaults => [
    for (final d in _source?.defaults ?? const <Directory>[]) d.path,
  ];

  /// The default folders currently in the library (not removed).
  List<String> get defaults => [
    for (final path in allDefaults)
      if (!_removedDefaults.contains(_norm(path))) path,
  ];

  /// Platform default folders the user explicitly removed.
  List<String> get removedDefaults => [
    for (final path in allDefaults)
      if (_removedDefaults.contains(_norm(path))) path,
  ];

  /// The folders the user added, in the order they were added.
  List<String> get added => [for (final f in _added) f.path];

  /// All folders in the library (non-removed defaults followed by added),
  /// along with whether each is currently active or muted.
  List<LibraryFolderEntry> get entries => [
    for (final path in defaults)
      LibraryFolderEntry(
        path: path,
        isDefault: true,
        enabled: !_disabled.contains(_norm(path)),
      ),
    for (final f in _added)
      LibraryFolderEntry(
        path: f.path,
        isDefault: false,
        enabled: !_disabled.contains(_norm(f.path)),
      ),
  ];

  bool isEnabled(String path) => !_disabled.contains(_norm(path));

  /// Reads the saved folders, muted states, and removed defaults, and on macOS
  /// reopens each added folder's bookmark before the first scan.
  Future<void> restore() async {
    final source = _source;
    if (source == null) return;
    _disabled = {for (final p in _settings.disabledFolders) _norm(p)};
    _removedDefaults = {
      for (final p in _settings.removedDefaultFolders) _norm(p),
    };
    final saved = <({String path, String? bookmark})>[];
    for (final raw in _settings.addedFolders) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        saved.add((
          path: json['path'] as String,
          bookmark: json['bookmark'] as String?,
        ));
      } on FormatException {
        continue;
      }
    }
    final restored = <({String path, String? bookmark})>[];
    for (final f in saved) {
      restored.add(await _reopen(f));
    }
    _added = restored;
    _apply();
    // A folder that moved is saved under its new path.
    await _save();
  }

  /// Asks for a folder and adds it to the library, then rescans.
  Future<AddFolderResult> add() async {
    final source = _source;
    if (source == null) return AddFolderResult.failed;
    final String? path;
    try {
      path = await _pick();
    } on PlatformException catch (e) {
      debugPrint('Folder picker failed: $e');
      return AddFolderResult.failed;
    }
    if (path == null) return AddFolderResult.cancelled;
    final normPath = _norm(path);

    // If the user re-picks a previously removed default folder, restore it.
    if (_removedDefaults.contains(normPath)) {
      _removedDefaults = {..._removedDefaults}..remove(normPath);
      _disabled = {..._disabled}..remove(normPath);
      _apply();
      await _save();
      await _library.load();
      return AddFolderResult.added;
    }

    // Reject exact duplicates or subfolders of an already active folder.
    final alreadyListed = entries.any((e) => _norm(e.path) == normPath);
    if (alreadyListed ||
        _covers(
          entries.where((e) => e.enabled).map((e) => e.path),
          path,
        )) {
      return AddFolderResult.alreadyIncluded;
    }

    String? bookmark;
    if (Platform.isMacOS) {
      try {
        bookmark = await _channel.invokeMethod<String>('bookmark', path);
      } on PlatformException catch (e) {
        debugPrint('Could not keep access to $path: $e');
        return AddFolderResult.failed;
      } on MissingPluginException {
        // No runner to ask (a test, or an unsandboxed build): the path
        // alone will have to do.
      }
    }
    _added = [..._added, (path: path, bookmark: bookmark)];
    _disabled = {..._disabled}..remove(normPath);
    _apply();
    await _save();
    await _library.load();
    return AddFolderResult.added;
  }

  /// Toggles whether [path] is scanned (active vs muted) and rescans.
  Future<void> setEnabled(String path, bool enabled) async {
    final normPath = _norm(path);
    final wasEnabled = !_disabled.contains(normPath);
    if (wasEnabled == enabled) return;
    _disabled = {..._disabled};
    if (enabled) {
      _disabled.remove(normPath);
    } else {
      _disabled.add(normPath);
    }
    _apply();
    await _save();
    await _library.load();
  }

  /// Takes an added or default folder out of the library and rescans.
  Future<void> remove(String path) async {
    final normPath = _norm(path);
    var changed = false;

    final beforeAdded = _added.length;
    _added = [
      for (final f in _added)
        if (_norm(f.path) != normPath) f,
    ];
    if (_added.length != beforeAdded) {
      changed = true;
    } else if (allDefaults.any((d) => _norm(d) == normPath) &&
        !_removedDefaults.contains(normPath)) {
      _removedDefaults = {..._removedDefaults, normPath};
      changed = true;
    }

    if (!changed) return;
    _disabled = {..._disabled}..remove(normPath);
    _apply();
    await _save();
    await _library.load();
  }

  /// Restores a previously removed default folder and rescans.
  Future<void> restoreDefault(String path) async {
    final normPath = _norm(path);
    if (!_removedDefaults.contains(normPath)) return;
    _removedDefaults = {..._removedDefaults}..remove(normPath);
    _disabled = {..._disabled}..remove(normPath);
    _apply();
    await _save();
    await _library.load();
  }

  /// Rescans all currently active library folders.
  Future<void> rescan() => _library.load();

  /// Opens [path] in the system file manager (Finder / Explorer / Files).
  Future<bool> reveal(String path) => _reveal(path);

  /// True when [path] is one of [roots] or inside one of them.
  static bool _covers(Iterable<String> roots, String path) {
    final target = _norm(path);
    for (final r in roots.map(_norm)) {
      if (target == r || target.startsWith('$r${Platform.pathSeparator}')) {
        return true;
      }
    }
    return false;
  }

  Future<({String path, String? bookmark})> _reopen(
    ({String path, String? bookmark}) folder,
  ) async {
    final bookmark = folder.bookmark;
    if (!Platform.isMacOS || bookmark == null) return folder;
    try {
      final opened = await _channel.invokeMapMethod<String, String>(
        'open',
        bookmark,
      );
      if (opened == null) return folder;
      return (
        path: opened['path'] ?? folder.path,
        bookmark: opened['bookmark'] ?? bookmark,
      );
    } on PlatformException catch (e) {
      debugPrint('Could not reopen ${folder.path}: $e');
      return folder;
    } on MissingPluginException {
      return folder;
    }
  }

  void _apply() {
    final source = _source;
    if (source != null) {
      source.added = [for (final f in _added) Directory(f.path)];
      source.activeRoots = [
        for (final entry in entries)
          if (entry.enabled) Directory(entry.path),
      ];
    }
    notifyListeners();
  }

  Future<void> _save() async {
    await _settings.setAddedFolders([
      for (final f in _added)
        jsonEncode({'path': f.path, 'bookmark': ?f.bookmark}),
    ]);
    await _settings.setDisabledFolders(_disabled.toList()..sort());
    await _settings.setRemovedDefaultFolders(_removedDefaults.toList()..sort());
  }
}
