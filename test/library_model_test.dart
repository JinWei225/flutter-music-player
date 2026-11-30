import 'dart:async';

import 'package:custom_music_player/core/library/library_model.dart';
import 'package:custom_music_player/core/models/track.dart';
import 'package:custom_music_player/platform/library_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// Each scan waits on its own completer, so a test can finish them in any
/// order.
class ManualSource implements LibrarySource {
  final scans = <Completer<List<Track>>>[];

  @override
  String get description => 'manual';

  @override
  Future<List<Track>> loadTracks() {
    final scan = Completer<List<Track>>();
    scans.add(scan);
    return scan.future;
  }
}

Track song(String title) => Track(
  path: '/m/$title.m4a',
  title: title,
  artist: 'A',
  album: 'B',
  albumArtist: 'A',
  duration: const Duration(minutes: 3),
);

void main() {
  test('a scan overtaken by a newer one is dropped', () async {
    final source = ManualSource();
    final library = LibraryModel(source);

    // Mute one folder, then another before the first rescan ends.
    final first = library.load();
    final second = library.load();

    source.scans[1].complete([song('Newest')]);
    await second;
    expect(library.sortedTracks.map((t) => t.title), ['Newest']);
    expect(library.isLoading, isFalse);

    // The older scan, with the folder list from before, ends last.
    source.scans[0].complete([song('Stale'), song('Newest')]);
    await first;
    expect(library.sortedTracks.map((t) => t.title), ['Newest']);
  });

  test('the spinner stays on until the newest scan ends', () async {
    final source = ManualSource();
    final library = LibraryModel(source);

    final first = library.load();
    final second = library.load();

    source.scans[0].complete([song('Stale')]);
    await first;
    expect(library.isLoading, isTrue);
    expect(library.hasLoaded, isFalse);

    source.scans[1].complete([song('Newest')]);
    await second;
    expect(library.isLoading, isFalse);
    expect(library.sortedTracks.map((t) => t.title), ['Newest']);
  });
}
