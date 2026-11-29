import 'package:flutter/foundation.dart';

import '../../platform/settings_store.dart';
import '../models/album.dart';
import '../models/track.dart';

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
  final Listenable _player;
  final Track? Function() _current;
  final List<Album> Function() _albums;
  List<String> _keys;

  /// Watches [player] and, whenever it changes, records the album that
  /// [current] (the playing track) belongs to among [albums].
  RecentAlbums(
    this._settings, {
    required this._player,
    required this._current,
    required this._albums,
  }) : _keys = _settings.recentAlbums {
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
    final track = _current();
    if (track == null) return;
    // The track's own album key is not always its album's: a song with a
    // guest ("NAYEON & SAM KIM") is grouped under the album's main artist.
    // So look the album up rather than build the key from the track.
    final key = _albums()
        .firstWhere(
          (a) => a.tracks.contains(track),
          orElse: () => Album(
            name: track.album,
            artist: track.effectiveAlbumArtist,
            year: null,
            tracks: const [],
          ),
        )
        .key;
    if (_keys.isNotEmpty && _keys.first == key) return;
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
