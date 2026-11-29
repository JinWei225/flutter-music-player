import 'package:flutter/foundation.dart';

import '../../platform/settings_store.dart';
import '../models/album.dart';
import '../player/player_model.dart';

/// The albums played most recently, newest first, kept across restarts for
/// Home's "Jump back in" row.
///
/// An album counts as played when one of its songs becomes the current
/// track, however it was started: from a list, an album page, the prompt, a
/// `mewsic://` link or the transport buttons.
class RecentAlbums extends ChangeNotifier {
  /// Enough to fill a wide row twice over.
  static const int limit = 12;

  final SettingsStore _settings;
  final PlayerModel _player;
  List<String> _keys;

  RecentAlbums(this._settings, this._player) : _keys = _settings.recentAlbums {
    _player.addListener(_onPlayer);
  }

  /// Album keys ([Album.key]), most recent first.
  List<String> get keys => List.unmodifiable(_keys);

  /// The recent albums still in [albums], most recent first. An album that
  /// has since been renamed or removed is skipped rather than shown empty.
  List<Album> resolve(List<Album> albums) {
    final byKey = {for (final a in albums) a.key: a};
    return [for (final k in _keys) ?byKey[k]];
  }

  void _onPlayer() {
    final key = _player.currentTrack?.albumKey;
    if (key == null || (_keys.isNotEmpty && _keys.first == key)) return;
    _keys = [key, ..._keys.where((k) => k != key)].take(limit).toList();
    notifyListeners();
    _settings.setRecentAlbums(_keys);
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    super.dispose();
  }
}
