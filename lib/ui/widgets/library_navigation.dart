import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/album.dart';
import '../../core/models/track.dart';

/// Lets a row or panel deep in the tree move the shell to an artist or an
/// album page. The shell puts one above everything it builds.
class LibraryNavigation extends InheritedWidget {
  final void Function(String artist) openArtist;
  final void Function(Album album) openAlbum;

  const LibraryNavigation({
    super.key,
    required this.openArtist,
    required this.openAlbum,
    required super.child,
  });

  static LibraryNavigation? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LibraryNavigation>();

  @override
  bool updateShouldNotify(LibraryNavigation old) => false;
}

/// The artist [track] is filed under: its album's artist, so a song with a
/// guest leads to the main artist's page.
String artistOf(BuildContext context, Track track) {
  for (final a in context.read<LibraryModel>().albums) {
    if (a.tracks.contains(track)) return a.artist;
  }
  return track.effectiveAlbumArtist;
}

/// A row's "Go to artist" callback, or null outside the shell (where there
/// is no artist page to go to).
VoidCallback? goToArtistAction(BuildContext context, Track track) {
  final nav = LibraryNavigation.maybeOf(context);
  if (nav == null) return null;
  return () => nav.openArtist(artistOf(context, track));
}

/// What the system file manager is called, for "Show in …".
String get fileManagerName => Platform.isMacOS
    ? 'Finder'
    : Platform.isWindows
    ? 'Explorer'
    : 'Files';

/// A row's "Show in Finder" callback: opens the file manager with the song
/// file selected. Null on a phone, or when the file's location is unknown.
VoidCallback? revealAction(BuildContext context, Track track) {
  final path = track.filePath;
  if (path == null) return null;
  if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
    return null;
  }
  return () async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', ['/select,', path]);
      } else {
        // Most Linux file managers cannot select a file; open its folder.
        await Process.run('xdg-open', [File(path).parent.path]);
      }
    } on ProcessException catch (e) {
      debugPrint('Could not show ${track.title}: $e');
    }
  };
}
