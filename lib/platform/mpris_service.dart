import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import '../core/models/track.dart';
import '../core/player/player_model.dart';
import 'artwork_cache.dart';

/// Puts the player on the session bus as an MPRIS media player, which is how
/// Linux desktops find something to show in their now-playing widgets, and
/// how media keys and `playerctl` reach it.
///
/// [PlayerModel] stays the single source of truth: calls from the bus are
/// forwarded to it, and its notifications are sent out as property changes.
///
/// Specification: https://specifications.freedesktop.org/mpris-spec/latest/
class MprisService {
  final PlayerModel player;
  final DBusClient Function() _connect;
  final Future<Uri?> Function(Track track) _artworkFor;

  MprisService(
    this.player, {
    DBusClient Function()? connect,
    Future<Uri?> Function(Track track)? artworkFor,
  }) : _connect = connect ?? DBusClient.session,
       _artworkFor = artworkFor ?? ArtworkCache().embeddedUriFor;

  static const busName = 'org.mpris.MediaPlayer2.mewsic';

  DBusClient? _client;
  _MprisObject? _object;
  StreamSubscription<Duration>? _jumps;

  /// Joins the bus. A machine without a session bus only goes without the
  /// desktop's controls, so a failure is logged rather than thrown.
  Future<void> start() async {
    try {
      final client = _client = _connect();
      final object = _object = _MprisObject(player, _artworkFor);
      await client.registerObject(object);

      // A second copy of the app gets a name of its own, as the
      // specification lays down, rather than no controls at all.
      final reply = await client.requestName(
        busName,
        flags: {DBusRequestNameFlag.doNotQueue},
      );
      if (reply == DBusRequestNameReply.exists) {
        await client.requestName('$busName.instance$pid');
      }

      player.addListener(object.publish);
      _jumps = player.positionJumps.listen(object.seeked);
      object.publish();
    } catch (e) {
      debugPrint('Could not offer media controls over MPRIS: $e');
    }
  }

  Future<void> dispose() async {
    final object = _object;
    if (object != null) player.removeListener(object.publish);
    await _jumps?.cancel();
    await _client?.close();
  }
}

class _MprisObject extends DBusObject {
  static const _root = 'org.mpris.MediaPlayer2';
  static const _player = 'org.mpris.MediaPlayer2.Player';

  /// How long the news of a new track waits for its cover. Sending it bare
  /// first would flash an empty cover in the widget on every skip.
  static const _artworkGrace = Duration(milliseconds: 500);

  final PlayerModel player;
  final Future<Uri?> Function(Track track) _artworkFor;

  _MprisObject(this.player, this._artworkFor)
    : super(DBusObjectPath('/org/mpris/MediaPlayer2')) {
    _sent = _playerProperties();
  }

  /// The track [_trackNumber] and [_artwork] belong to.
  String? _trackPath;

  /// Counts the tracks shown so far, to give each an id. File paths cannot
  /// serve: an id has to be a D-Bus object path.
  int _trackNumber = 0;
  Uri? _artwork;

  /// Running while a new track's metadata is held back for its cover.
  Timer? _awaitingArtwork;

  /// The properties as clients last heard them, so that only what changed is
  /// sent: the model also notifies for things MPRIS has no notion of.
  late Map<String, DBusValue> _sent;

  // --- state out ------------------------------------------------------------

  void publish() {
    _followTrack();
    final now = _playerProperties();
    if (_awaitingArtwork != null) now['Metadata'] = _sent['Metadata']!;
    final changed = {
      for (final MapEntry(:key, :value) in now.entries)
        if (value != _sent[key]) key: value,
    };
    if (changed.isEmpty) return;
    _sent = now;
    _send(emitPropertiesChanged(_player, changedProperties: changed));
  }

  /// Clients work the position out for themselves while a track plays on, and
  /// are only told when it jumps.
  void seeked(Duration position) {
    publish();
    _send(emitSignal(_player, 'Seeked', [DBusInt64(position.inMicroseconds)]));
  }

  void _send(Future<void> signal) => unawaited(
    signal.catchError((Object e) => debugPrint('Could not signal MPRIS: $e')),
  );

  /// Gives a newly current track its id and starts looking up its cover.
  void _followTrack() {
    final track = player.currentTrack;
    if (track?.path == _trackPath) return;
    _trackPath = track?.path;
    _artwork = null;
    _awaitingArtwork?.cancel();
    _awaitingArtwork = null;
    if (track == null) return;

    final number = ++_trackNumber;
    _awaitingArtwork = Timer(_artworkGrace, _stopAwaitingArtwork);
    _artworkFor(track)
        .catchError((Object e) {
          debugPrint('Could not resolve artwork for ${track.title}: $e');
          return null;
        })
        .then((uri) {
          // A skip may have moved on to another track meanwhile.
          if (number != _trackNumber) return;
          _artwork = uri;
          _stopAwaitingArtwork();
        });
  }

  void _stopAwaitingArtwork() {
    _awaitingArtwork?.cancel();
    _awaitingArtwork = null;
    publish();
  }

  DBusObjectPath get _trackId => DBusObjectPath(
    _trackPath == null
        ? '/org/mpris/MediaPlayer2/TrackList/NoTrack'
        : '/com/jinwei/custom_music_player/track/$_trackNumber',
  );

  Map<String, DBusValue> _rootProperties() => {
    'CanQuit': const DBusBoolean(false),
    'CanRaise': const DBusBoolean(false),
    'HasTrackList': const DBusBoolean(false),
    'Identity': const DBusString('Mewsic'),
    // Where the widget finds the app's icon; see packaging/install.sh.
    'DesktopEntry': const DBusString('com.jinwei.custom_music_player'),
    'SupportedUriSchemes': DBusArray.string([]),
    'SupportedMimeTypes': DBusArray.string([]),
  };

  /// Everything but Position, which the specification keeps out of change
  /// signals.
  Map<String, DBusValue> _playerProperties() {
    final hasTrack = DBusBoolean(player.hasTrack);
    return {
      'PlaybackStatus': DBusString(
        !player.hasTrack
            ? 'Stopped'
            : player.isPlaying
            ? 'Playing'
            : 'Paused',
      ),
      'LoopStatus': DBusString(switch (player.repeat) {
        RepeatMode.off => 'None',
        RepeatMode.one => 'Track',
        RepeatMode.all => 'Playlist',
      }),
      'Shuffle': DBusBoolean(player.shuffle),
      'Volume': DBusDouble(player.volume),
      'Rate': const DBusDouble(1),
      'MinimumRate': const DBusDouble(1),
      'MaximumRate': const DBusDouble(1),
      'Metadata': _metadata(),
      'CanGoNext': hasTrack,
      'CanGoPrevious': hasTrack,
      'CanPlay': hasTrack,
      'CanPause': hasTrack,
      'CanSeek': hasTrack,
      'CanControl': const DBusBoolean(true),
    };
  }

  DBusValue _metadata() {
    final track = player.currentTrack;
    return DBusDict.stringVariant({
      'mpris:trackid': _trackId,
      if (track != null) ...{
        'xesam:title': _text(track.title),
        'xesam:artist': DBusArray(DBusSignature('s'), [_text(track.artist)]),
        'xesam:album': _text(track.album),
        'xesam:albumArtist': DBusArray(DBusSignature('s'), [
          _text(track.effectiveAlbumArtist),
        ]),
        'xesam:url': DBusString(Uri.file(track.path).toString()),
        if (track.trackNumber case final number?)
          'xesam:trackNumber': DBusInt32(number),
        if (track.discNumber case final number?)
          'xesam:discNumber': DBusInt32(number),
        if (track.duration case final length?)
          'mpris:length': DBusInt64(length.inMicroseconds),
        if (_artwork case final uri?) 'mpris:artUrl': DBusString('$uri'),
      },
    });
  }

  /// Tags can hold NULs, and the bus disconnects a client that sends one.
  static DBusString _text(String tag) => DBusString(tag.replaceAll('\x00', ''));

  // --- commands in ----------------------------------------------------------

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    _followTrack();
    if (call.interface == _root) {
      return switch (call.name) {
        // Nothing to do, as CanRaise and CanQuit say.
        'Raise' || 'Quit' => DBusMethodSuccessResponse(),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    if (call.interface != _player) {
      return DBusMethodErrorResponse.unknownInterface();
    }

    switch (call.name) {
      case 'Play':
        _run(player.resume);
      case 'Pause':
        _run(player.pause);
      case 'PlayPause':
        _run(player.togglePlayPause);
      case 'Next':
        _run(player.next);
      case 'Previous':
        _run(player.previous);
      case 'Stop':
        _run(() async {
          if (!player.hasTrack) return;
          await player.pause();
          await player.seek(Duration.zero);
        });
      case 'Seek':
        if (call.signature != DBusSignature('x')) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        _seekBy(Duration(microseconds: call.values[0].asInt64()));
      case 'SetPosition':
        if (call.signature != DBusSignature('ox')) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        _setPosition(
          call.values[0].asObjectPath(),
          Duration(microseconds: call.values[1].asInt64()),
        );
      case 'OpenUri':
        return DBusMethodErrorResponse.notSupported();
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }

  /// Starts [command] without waiting for it: just_audio's play() is only
  /// done once playback stops again, long after the caller has given up.
  void _run(Future<void> Function() command) => unawaited(
    command().catchError((Object e) => debugPrint('MPRIS command failed: $e')),
  );

  /// Before the start means the start, and past the end means the next
  /// track, both as the specification has it.
  void _seekBy(Duration offset) {
    final track = player.currentTrack;
    if (track == null) return;
    final target = player.position + offset;
    final length = track.duration;
    if (length != null && target > length) {
      _run(player.next);
    } else {
      _run(() => player.seek(target.isNegative ? Duration.zero : target));
    }
  }

  /// Ignored, as the specification asks, for a position outside the track or
  /// for a track that is no longer the current one.
  void _setPosition(DBusObjectPath trackId, Duration position) {
    final track = player.currentTrack;
    if (track == null || trackId != _trackId || position.isNegative) return;
    final length = track.duration;
    if (length != null && position > length) return;
    _run(() => player.seek(position));
  }

  // --- properties -----------------------------------------------------------

  Map<String, DBusValue>? _properties(String interface) {
    _followTrack();
    return switch (interface) {
      _root => _rootProperties(),
      _player => {
        ..._playerProperties(),
        'Position': DBusInt64(
          player.hasTrack ? player.position.inMicroseconds : 0,
        ),
      },
      _ => null,
    };
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = _properties(interface)?[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_properties(interface) ?? {});

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    final current = _properties(interface)?[name];
    if (current == null) return DBusMethodErrorResponse.unknownProperty();
    if (!_writable.contains(name)) {
      return DBusMethodErrorResponse.propertyReadOnly();
    }
    if (value.signature != current.signature) {
      return DBusMethodErrorResponse.invalidArgs();
    }

    switch (name) {
      case 'Volume':
        _run(() => player.setVolume(value.asDouble()));
      case 'Shuffle':
        if (value.asBoolean() != player.shuffle) player.toggleShuffle();
      case 'LoopStatus':
        final repeat = switch (value.asString()) {
          'None' => RepeatMode.off,
          'Track' => RepeatMode.one,
          'Playlist' => RepeatMode.all,
          _ => null,
        };
        if (repeat == null) return DBusMethodErrorResponse.invalidArgs();
        player.setRepeat(repeat);
      case 'Rate':
        // Fixed at 1, as MinimumRate and MaximumRate say.
        break;
    }
    return DBusMethodSuccessResponse();
  }

  static const _writable = {'Volume', 'Shuffle', 'LoopStatus', 'Rate'};

  @override
  List<DBusIntrospectInterface> introspect() {
    List<DBusIntrospectProperty> properties(String interface) => [
      for (final MapEntry(:key, :value) in _properties(interface)!.entries)
        DBusIntrospectProperty(
          key,
          value.signature,
          access: _writable.contains(key)
              ? DBusPropertyAccess.readwrite
              : DBusPropertyAccess.read,
        ),
    ];
    DBusIntrospectArgument input(String type, String name) =>
        DBusIntrospectArgument(
          DBusSignature(type),
          DBusArgumentDirection.in_,
          name: name,
        );

    return [
      DBusIntrospectInterface(
        _root,
        methods: [DBusIntrospectMethod('Raise'), DBusIntrospectMethod('Quit')],
        properties: properties(_root),
      ),
      DBusIntrospectInterface(
        _player,
        methods: [
          for (final name in const [
            'Play',
            'Pause',
            'PlayPause',
            'Stop',
            'Next',
            'Previous',
          ])
            DBusIntrospectMethod(name),
          DBusIntrospectMethod('Seek', args: [input('x', 'Offset')]),
          DBusIntrospectMethod(
            'SetPosition',
            args: [input('o', 'TrackId'), input('x', 'Position')],
          ),
          DBusIntrospectMethod('OpenUri', args: [input('s', 'Uri')]),
        ],
        signals: [
          DBusIntrospectSignal(
            'Seeked',
            args: [
              DBusIntrospectArgument(
                DBusSignature('x'),
                DBusArgumentDirection.out,
                name: 'Position',
              ),
            ],
          ),
        ],
        properties: properties(_player),
      ),
    ];
  }
}
