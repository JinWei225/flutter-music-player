import 'package:flutter/material.dart';

import '../../core/models/track.dart';
import '../album_palette.dart';
import '../sleeve.dart';
import '../theme.dart';

/// Gives [builder]'s subtree the colours of [track]'s cover: the album's
/// palette, and a theme ([AppTheme.forAlbum]) in which Mewsic's orange is
/// replaced by the album's accent. Until the cover has been read, and for a
/// song without one, the fallback palette is used.
///
/// With nothing playing there is no album to take colours from, so the
/// subtree keeps the app's own theme, light or dark, and [builder] gets a
/// palette made of that theme's surface and orange.
class AlbumTheme extends StatelessWidget {
  final Track? track;
  final Widget Function(BuildContext context, AlbumPalette palette) builder;

  const AlbumTheme({super.key, required this.track, required this.builder});

  @override
  Widget build(BuildContext context) {
    final t = track;
    if (t == null) {
      final s = SleeveColors.of(context);
      return builder(
        context,
        AlbumPalette(background: s.surface, accent: s.mew, onAccent: s.onMew),
      );
    }
    // Starting from a palette already worked out matters: starting from the
    // fallback, the theme would spend its first 400 ms fading to the album's
    // colours, rebuilding everything under it on every frame -- right while
    // Now Playing slides in.
    return FutureBuilder<AlbumPalette>(
      future: AlbumPalettes.instance.forTrack(t),
      initialData: AlbumPalettes.instance.peek(t),
      builder: (context, snapshot) =>
          _themed(snapshot.data ?? AlbumPalette.fallback),
    );
  }

  Widget _themed(AlbumPalette palette) => AnimatedTheme(
    data: AppTheme.forAlbum(palette),
    duration: const Duration(milliseconds: 400),
    child: Builder(builder: (context) => builder(context, palette)),
  );
}
