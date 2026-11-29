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

/// The folders the library is read from: the platform defaults, plus any the
/// user adds from the sidebar, kept across restarts.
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

  List<({String path, String? bookmark})> _added = [];

  LibraryFolders(
    this._settings,
    this._source,
    this._library, {
    Future<String?> Function()? pick,
  }) : _pick = pick ?? _systemPicker;

  static Future<String?> _systemPicker() =>
      getDirectoryPath(confirmButtonText: 'Add folder');

  bool get supported => _source != null;

  /// The folders scanned whatever the user does.
  List<String> get defaults => [
    for (final d in _source?.defaults ?? const <Directory>[]) d.path,
  ];

  /// The folders the user added, in the order they were added.
  List<String> get added => [for (final f in _added) f.path];

  /// Reads the saved folders and, on macOS, reopens each one's bookmark, so
  /// the first scan already includes them. A folder that can no longer be
  /// opened (deleted, or on a drive that is not plugged in) is kept, so it
  /// comes back when it does; the scan just finds nothing there.
  Future<void> restore() async {
    final source = _source;
    if (source == null) return;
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
    if (_covers(source.roots.map((d) => d.path), path)) {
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
    _apply();
    await _save();
    await _library.load();
    return AddFolderResult.added;
  }

  /// Takes an added folder out of the library and rescans.
  Future<void> remove(String path) async {
    final before = _added.length;
    _added = [
      for (final f in _added)
        if (f.path != path) f,
    ];
    if (_added.length == before) return;
    _apply();
    await _save();
    await _library.load();
  }

  /// True when [path] is one of [roots] or inside one of them.
  static bool _covers(Iterable<String> roots, String path) {
    String norm(String p) =>
        p.endsWith(Platform.pathSeparator) ? p.substring(0, p.length - 1) : p;
    final target = norm(path);
    for (final r in roots.map(norm)) {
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
    _source?.added = [for (final f in _added) Directory(f.path)];
    notifyListeners();
  }

  Future<void> _save() => _settings.setAddedFolders([
    for (final f in _added)
      jsonEncode({'path': f.path, 'bookmark': ?f.bookmark}),
  ]);
}
