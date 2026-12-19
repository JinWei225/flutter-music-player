@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:custom_music_player/core/models/track.dart';
import 'package:custom_music_player/core/player/player_model.dart';
import 'package:custom_music_player/platform/mpris_service.dart';
import 'package:custom_music_player/platform/settings_store.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'player_test.dart' show FakeAudioBackend;

Track track(int n) => Track(
  path: '/music/Song $n.m4a',
  title: 'Song $n',
  artist: 'Artist',
  album: 'Album',
  albumArtist: '',
  trackNumber: n,
  duration: const Duration(minutes: 3),
);

/// just_audio's play() is only done once playback stops again.
class _NeverDonePlaying extends FakeAudioBackend {
  @override
  Future<void> play() {
    super.play();
    return Completer<void>().future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const iface = 'org.mpris.MediaPlayer2.Player';

  late Directory dir;
  late DBusServer server;
  late DBusAddress address;
  late DBusClient client;
  late FakeAudioBackend audio;
  late PlayerModel player;
  late MprisService service;
  late DBusRemoteObject remote;
  late Future<Uri?> Function(Track) artwork;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mpris_test');
    server = DBusServer();
    address = await server.listenAddress(DBusAddress.unix(dir: dir));
    client = DBusClient(address);
    SharedPreferences.setMockInitialValues({});
    audio = _NeverDonePlaying();
    player = PlayerModel(await SettingsStore.open(), audio: audio);
    artwork = (t) async => Uri.file('/covers/${t.trackNumber}.png');
    service = MprisService(
      player,
      connect: () => DBusClient(address),
      artworkFor: (t) => artwork(t),
    );
    await service.start();
    remote = DBusRemoteObject(
      client,
      name: MprisService.busName,
      path: DBusObjectPath('/org/mpris/MediaPlayer2'),
    );
  });

  tearDown(() async {
    await service.dispose();
    await client.close();
    await server.close();
    await dir.delete(recursive: true);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  Future<void> playAll({int from = 0}) async {
    unawaited(
      player.playTracks([for (var i = 1; i <= 3; i++) track(i)],
          startIndex: from),
    );
    await settle();
    player.setRepeat(RepeatMode.all); // any notification, as the engine sends
    await settle();
  }

  Future<DBusValue> get(String name) => remote.getProperty(iface, name);
  Future<Map<String, DBusValue>> metadata() async =>
      (await get('Metadata')).asStringVariantDict();
  Future<void> call(String name, [List<DBusValue> values = const []]) async {
    await remote
        .callMethod(iface, name, values, replySignature: DBusSignature(''))
        .timeout(const Duration(seconds: 2));
    await settle();
  }

  test('is stopped, with nothing to control, before anything plays', () async {
    expect(await get('PlaybackStatus'), const DBusString('Stopped'));
    expect(await get('CanPlay'), const DBusBoolean(false));
    expect((await metadata()).keys, ['mpris:trackid']);
    await call('Play');
    await call('Stop');
    expect(await get('PlaybackStatus'), const DBusString('Stopped'));
  });

  test('describes the playing track, cover included', () async {
    await playAll();
    expect(await get('PlaybackStatus'), const DBusString('Playing'));
    final data = await metadata();
    expect(data['xesam:title'], const DBusString('Song 1'));
    expect(data['xesam:artist'], DBusArray.string(['Artist']));
    expect(data['xesam:url'], const DBusString('file:///music/Song%201.m4a'));
    expect(data['mpris:length'], const DBusInt64(180000000));
    expect(data['mpris:artUrl'], const DBusString('file:///covers/1.png'));
  });

  test('a tag holding a NUL does not cost the connection', () async {
    unawaited(player.playTracks([track(1).copyWith(title: 'So\x00ng')]));
    await settle();
    expect((await metadata())['xesam:title'], const DBusString('Song'));
  });

  test('carries out the transport commands', () async {
    await playAll();
    await call('Next');
    expect(player.currentTrack, track(2));
    await call('Previous');
    expect(player.currentTrack, track(1));
    await call('PlayPause');
    expect(await get('PlaybackStatus'), const DBusString('Paused'));
    await call('Play');
    expect(await get('PlaybackStatus'), const DBusString('Playing'));
    audio.position = const Duration(seconds: 40);
    await call('Stop');
    expect(player.isPlaying, isFalse);
    expect(audio.position, Duration.zero);
  });

  test('reports the position live and seeks within the track', () async {
    await playAll();
    audio.position = const Duration(seconds: 40);
    expect(await get('Position'), const DBusInt64(40000000));

    final seeked = DBusRemoteObjectSignalStream(
      object: remote,
      interface: iface,
      name: 'Seeked',
    ).first;
    await settle();
    await call('Seek', [const DBusInt64(10000000)]);
    expect(audio.position, const Duration(seconds: 50));
    expect((await seeked).values, [const DBusInt64(50000000)]);

    await call('Seek', [const DBusInt64(-90000000)]);
    expect(audio.position, Duration.zero);

    await call('Seek', [const DBusInt64(600000000)]);
    expect(player.currentTrack, track(2), reason: 'past the end is next');
  });

  test('SetPosition only moves the track it names', () async {
    await playAll();
    final first = (await metadata())['mpris:trackid']!;
    await call('SetPosition', [first, const DBusInt64(30000000)]);
    expect(audio.position, const Duration(seconds: 30));
    await call('SetPosition', [first, const DBusInt64(999000000)]);
    expect(audio.position, const Duration(seconds: 30));

    await player.seek(Duration.zero);
    await call('Next');
    await call('SetPosition', [first, const DBusInt64(30000000)]);
    expect(audio.position, Duration.zero);
  });

  test('volume, shuffle and repeat can be read and set', () async {
    await playAll();
    await remote.setProperty(iface, 'Volume', const DBusDouble(0.25));
    await remote.setProperty(iface, 'Shuffle', const DBusBoolean(true));
    await remote.setProperty(iface, 'LoopStatus', const DBusString('Track'));
    await settle();
    expect(player.volume, 0.25);
    expect(player.shuffle, isTrue);
    expect(player.repeat, RepeatMode.one);
    expect(await get('LoopStatus'), const DBusString('Track'));
    expect(
      remote.setProperty(iface, 'CanPlay', const DBusBoolean(false)),
      throwsA(isA<DBusPropertyReadOnlyException>()),
    );
  });

  test('announces a new track once, together with its cover', () async {
    await playAll();
    final cover = Completer<Uri?>();
    artwork = (_) => cover.future;
    final titles = <(DBusValue?, DBusValue?)>[];
    final sub = remote.propertiesChanged.listen((signal) {
      final data = signal.changedProperties['Metadata']?.asStringVariantDict();
      if (data != null) titles.add((data['xesam:title'], data['mpris:artUrl']));
    });
    await settle();
    await call('Next');
    player.setRepeat(RepeatMode.one);
    await settle();
    expect(titles, isEmpty, reason: 'held back for the cover');
    cover.complete(Uri.file('/covers/2.png'));
    await settle();
    expect(titles, [
      (const DBusString('Song 2'), const DBusString('file:///covers/2.png')),
    ]);
    await sub.cancel();
  });

  test('a second copy of the app gets a name of its own', () async {
    final second = MprisService(
      player,
      connect: () => DBusClient(address),
      artworkFor: (_) async => null,
    );
    await second.start();
    expect(
      await client.listNames(),
      containsAll([MprisService.busName, '${MprisService.busName}.instance$pid']),
    );
    await second.dispose();
  });

  test('a missing bus does not stop the app', () async {
    final stranded = MprisService(
      player,
      connect: () => DBusClient(DBusAddress.unix(path: '${dir.path}/none')),
    );
    await stranded.start().timeout(const Duration(seconds: 5));
  });
}
