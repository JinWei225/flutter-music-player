import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';

import '../core/models/track.dart';
import '../core/player/player_model.dart';
import 'artwork_cache.dart';

/// Bridges the app's [PlayerModel] to the system's media session. On Android
/// that is what keeps audio alive in the background and draws the
/// lock-screen and notification controls; on macOS it is Now Playing in the
/// menu bar and Control Center, and the media keys.
///
/// The handler owns the [AudioPlayer] so that the session and the app drive the
/// same player. [PlayerModel] stays the single source of truth for the queue,
/// shuffle and repeat; transport buttons from the system are forwarded to it,
/// and its notifications are mirrored back out as session state.
class MewsicAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer player = AudioPlayer();
  final ArtworkCache _artwork = ArtworkCache();

  PlayerModel? _model;

  /// Art lookup is async. A track is published once its cover is ready; only
  /// a cover slower than [_artworkGrace] is attached afterwards. Tracks which
  /// track that resolution was for, so a slow read cannot attach the wrong
  /// cover after a skip.
  String? _artworkPendingFor;

  /// How long a new track waits for its cover before it is published without
  /// one. Publishing it bare first would flash the app icon in the
  /// notification until the cover lands, so it is worth a short wait, but not
  /// an unbounded one.
  static const _artworkGrace = Duration(milliseconds: 1500);

  /// The item the session should be showing. It can be ahead of
  /// [mediaItem] while an update is held back by [_setMediaItem].
  MediaItem? _item;

  /// Time since an item last went out to the platform, and the timer of an
  /// update waiting for its turn.
  Stopwatch? _sinceSent;
  Timer? _held;

  /// Least time between two items sent to the platform. audio_service hands
  /// each item to Android on a thread of its own, so two sent close together
  /// can be applied in either order: a track's cover could be overwritten by
  /// its own earlier, artless item, leaving the notification with the app
  /// icon. Spacing them out keeps the last one sent the one that stays.
  static const _mediaItemSpacing = Duration(milliseconds: 300);

  MewsicAudioHandler() {
    // Position/buffering changes come straight from the player.
    player.playbackEventStream.listen(
      (_) => _publish(),
      onError: (Object _, StackTrace _) => _publish(),
    );
  }

  /// Connects the handler to the app's player. Called once at startup, after
  /// [PlayerModel] has been built around this handler's [player].
  void bind(PlayerModel model) {
    _model = model;
    model.addListener(_publish);
    _publish();
  }

  // --- commands from the notification / lock screen -------------------------

  @override
  Future<void> play() async => _model?.resume();

  @override
  Future<void> pause() async => _model?.pause();

  @override
  Future<void> skipToNext() async => _model?.next();

  @override
  Future<void> skipToPrevious() async => _model?.previous();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  /// Swiping the app away in Recents (Android) quits it: the music stops and
  /// the notification goes. audio_service leaves this empty by default, so
  /// the foreground service kept playing with nothing on screen to stop it.
  /// Pausing through the model first keeps the app's own state in step, in
  /// case Android reuses the process when the app is next opened.
  @override
  Future<void> onTaskRemoved() async {
    await _model?.pause();
    await stop();
  }

  // --- state published to the session ---------------------------------------

  void _publish() {
    final model = _model;
    final track = model?.currentTrack;

    if (track != null) {
      final current = _item;
      if (current != null && current.id == track.path) {
        if (current.title != track.title ||
            current.artist != track.artist ||
            current.album != track.album ||
            current.duration != track.duration) {
          // Same file, new tags (Edit Info on the playing track): the cover is
          // unchanged, so keep whatever art has already been resolved.
          _setMediaItem(_toMediaItem(track, artUri: current.artUri));
        }
      } else if (_artworkPendingFor != track.path) {
        _publishWithArtwork(track);
      }
    } else {
      _artworkPendingFor = null;
      if (_item != null) _setMediaItem(null);
    }

    final playing = player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _processingState,
        playing: playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: model?.currentQueuePosition,
      ),
    );
  }

  AudioProcessingState get _processingState =>
      switch (player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      };

  /// Publishes [track] with its cover attached, so the system never sees the
  /// item without art. A cover slower than [_artworkGrace] is attached once it
  /// arrives instead.
  Future<void> _publishWithArtwork(Track track) async {
    _artworkPendingFor = track.path;
    final art = _artwork.uriFor(track);
    // If a skip returns below before `art` is awaited again, its failure
    // would otherwise surface as an unhandled error.
    art.ignore();

    Uri? uri;
    var timedOut = false;
    try {
      uri = await art.timeout(_artworkGrace);
    } on TimeoutException {
      timedOut = true;
    } catch (e) {
      debugPrint('Could not resolve artwork for ${track.title}: $e');
    }
    if (_superseded(track)) return;
    _setMediaItem(_toMediaItem(_latest(track), artUri: uri));
    if (!timedOut) return;

    try {
      uri = await art;
    } catch (e) {
      debugPrint('Could not resolve artwork for ${track.title}: $e');
      return;
    }
    if (_superseded(track)) return;
    _setMediaItem(_toMediaItem(_latest(track), artUri: uri));
  }

  /// Makes [item] the session's item. It goes out at once unless another
  /// went out less than [_mediaItemSpacing] ago; then it waits out the rest,
  /// and only the newest of the items set meanwhile is sent.
  void _setMediaItem(MediaItem? item) {
    _item = item;
    if (_held != null) return;
    final since = _sinceSent?.elapsed;
    if (since == null || since >= _mediaItemSpacing) {
      _sendMediaItem();
    } else {
      _held = Timer(_mediaItemSpacing - since, () {
        _held = null;
        _sendMediaItem();
      });
    }
  }

  void _sendMediaItem() {
    _sinceSent = Stopwatch()..start();
    mediaItem.add(_item);
  }

  /// True once a skip has moved on from [track] while its cover was loading.
  bool _superseded(Track track) {
    final stale = _artworkPendingFor != track.path ||
        _model?.currentTrack?.path != track.path;
    // Nothing else will publish this track if it comes back later while the
    // marker still says it is in progress.
    if (stale && _artworkPendingFor == track.path) _artworkPendingFor = null;
    return stale;
  }

  /// [track] as the model holds it now: its tags may have been edited while
  /// the cover was loading.
  Track _latest(Track track) {
    final now = _model?.currentTrack;
    return now != null && now.path == track.path ? now : track;
  }

  static MediaItem _toMediaItem(Track track, {required Uri? artUri}) =>
      MediaItem(
        id: track.path,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
        artUri: artUri,
      );
}
