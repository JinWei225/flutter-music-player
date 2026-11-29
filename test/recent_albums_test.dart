import 'package:custom_music_player/core/library/recent_albums.dart';
import 'package:custom_music_player/core/models/album.dart';
import 'package:custom_music_player/core/models/artist.dart';
import 'package:custom_music_player/core/models/track.dart';
import 'package:custom_music_player/platform/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track t(String title, String artist, String album, {int? track}) => Track(
  path: '/m/$album/$title.m4a',
  title: title,
  artist: artist,
  album: album,
  albumArtist: '',
  trackNumber: track,
);

void main() {
  final library = [
    t('ABCD', 'NAYEON', 'NA', track: 1),
    t('Heaven', 'NAYEON & SAM KIM', 'NA', track: 3),
    t('Air', 'YEJI', 'AIR - EP', track: 1),
    t('CAKE', 'ITZY', 'KILL MY DOUBT - EP', track: 2),
    t('Bratty', 'ITZY', 'KILL MY DOUBT - EP', track: 5),
  ];
  final albums = Album.group(library);

  group('RecentAlbums', () {
    late SettingsStore settings;
    late ValueNotifier<Track?> playing;
    late RecentAlbums recent;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      settings = await SettingsStore.open();
      playing = ValueNotifier(null);
      recent = RecentAlbums(
        settings,
        player: playing,
        current: () => playing.value,
        albums: () => albums,
      );
    });

    test('puts the playing album first and remembers it', () {
      playing.value = library[2]; // Air
      playing.value = library[3]; // CAKE
      playing.value = library[4]; // Bratty, same album: no change

      expect(recent.resolve(albums).map((a) => a.name), [
        'KILL MY DOUBT - EP',
        'AIR - EP',
      ]);
      expect(settings.recentAlbums, recent.keys);
    });

    test('a song with a guest counts for its album', () {
      // Its own album key names "NAYEON & SAM KIM"; the album is NAYEON's.
      playing.value = library[1];
      expect(recent.resolve(albums).single.name, 'NA');
    });

    test('keeps only the most recent few', () {
      final many = [
        for (var i = 0; i < RecentAlbums.limit + 3; i++) t('S$i', 'A', 'Al$i'),
      ];
      final manyAlbums = Album.group(many);
      final r = RecentAlbums(
        settings,
        player: playing,
        current: () => playing.value,
        albums: () => manyAlbums,
      );
      for (final track in many) {
        playing.value = track;
      }
      expect(r.keys.length, RecentAlbums.limit);
      expect(r.resolve(manyAlbums).first.name, 'Al${RecentAlbums.limit + 2}');
    });
  });

  test('artists group by album artist, alphabetically', () {
    final artists = Artist.group(albums);
    expect(artists.map((a) => a.name), ['ITZY', 'NAYEON', 'YEJI']);
    final nayeon = artists[1];
    // The guest track stays with NAYEON rather than making a new artist.
    expect(nayeon.songCount, 2);
    expect(nayeon.tracks.map((x) => x.title), ['ABCD', 'Heaven']);
  });
}
