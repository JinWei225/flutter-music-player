import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models/track.dart';
import '../../platform/artwork_store.dart';
import '../sleeve.dart';

/// A track's embedded cover with rounded corners, or a soft tinted tile
/// with a music note when it has none (or when no [track] is given, as in
/// an empty player bar).
class AlbumArt extends StatelessWidget {
  final double size;
  final Track? track;

  /// Placeholder colour: the tile is this at low alpha and the note is drawn
  /// in it at full strength. Defaults to the plain raised ground.
  final Color? tint;

  /// Corner radius; scales with the cover unless given.
  final double? radius;

  /// A circle instead of a rounded square, for artists.
  final bool circle;

  const AlbumArt({
    super.key,
    required this.size,
    this.track,
    this.tint,
    this.radius,
    this.circle = false,
  });

  BorderRadius get _corners => BorderRadius.circular(
    circle ? size / 2 : (radius ?? (size * 0.08).clamp(6.0, 24.0)),
  );

  @override
  Widget build(BuildContext context) {
    final t = track;
    final placeholder = _Placeholder(size: size, tint: tint, corners: _corners);
    if (t == null) return placeholder;

    return FutureBuilder<Uint8List?>(
      future: ArtworkStore.instance.forTrack(t),
      initialData: ArtworkStore.instance.peek(t),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return placeholder;
        // Covers are stored at 1200px; decode at the size actually drawn so a
        // grid of tiles does not hold a grid of full-size bitmaps.
        final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
        return Container(
          width: size,
          height: size,
          // A hairline of light round the edge keeps a dark cover from
          // melting into a dark backdrop.
          foregroundDecoration: BoxDecoration(
            borderRadius: _corners,
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: ClipRRect(
            borderRadius: _corners,
            child: Image.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: pixels > 0 ? pixels : null,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            ),
          ),
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  final double size;
  final Color? tint;
  final BorderRadius corners;

  const _Placeholder({required this.size, this.tint, required this.corners});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final t = tint;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t == null ? s.raised : t.withValues(alpha: 0.16),
        borderRadius: corners,
      ),
      // A thumbnail is too small for the note to read; it stays a plain tile.
      child: size < 40
          ? null
          : Icon(
              Icons.music_note_rounded,
              size: (size * 0.3).clamp(18.0, 56.0),
              color: t ?? s.faint,
            ),
    );
  }
}
