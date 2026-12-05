import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../core/models/track.dart';
import '../platform/artwork_store.dart';

/// Album covers blurred into a soft glow of their colours, drawn once per
/// cover and kept.
///
/// The glows behind the library and Now Playing used to blur the cover live
/// across the whole window. Impeller keeps no rasterised copy of a layer, so
/// that blur was redone on every frame: about sixty times a second while the
/// seek bar moves, and for both glows at once while Now Playing slides in
/// over the library, which made the slide stutter. Blurred this far, the
/// cover keeps nothing but a few soft colours, so a blurred thumbnail
/// stretched over the window looks the same and costs one textured
/// rectangle a frame.
///
/// Tied to the cover future [ArtworkStore] hands out, as [AlbumPalettes] is,
/// so a cover that changed on disk is blurred afresh after a rescan.
class BlurredCovers {
  static final instance = BlurredCovers();

  /// How far the cover is blurred, as a fraction of its width: about what
  /// the 80 to 90 pixels the glows used to be blurred by came to on a
  /// full-screen window. One amount for every glow, so the one behind the
  /// library is already drawn when Now Playing opens over it.
  static const double _blur = 0.05;

  /// Width the cover is shrunk to before blurring. Past what a blur this
  /// wide can show; smaller starts to show the stretch as soft blocks.
  static const int _width = 128;

  final _pending = Expando<Future<ui.Image?>>('blurred cover');
  final _ready = Expando<ui.Image>('blurred cover, drawn');

  /// The blurred cover if it has already been drawn, so a page can show it
  /// on its first frame rather than a frame later.
  ui.Image? peek(Track track) => _ready[ArtworkStore.instance.forTrack(track)];

  /// [track]'s cover, blurred; null for a track without one.
  Future<ui.Image?> forTrack(Track track) {
    final cover = ArtworkStore.instance.forTrack(track);
    return _pending[cover] ??= _render(cover).then((image) {
      if (image != null) _ready[cover] = image;
      return image;
    });
  }

  static Future<ui.Image?> _render(Future<Uint8List?> cover) async {
    try {
      final bytes = await cover;
      if (bytes == null) return null;
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: _width);
      final ui.Image thumb;
      try {
        thumb = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      try {
        final sigma = _blur * thumb.width;
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawImage(
          thumb,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.mirror,
            ),
        );
        final picture = recorder.endRecording();
        try {
          return await picture.toImage(thumb.width, thumb.height);
        } finally {
          picture.dispose();
        }
      } finally {
        thumb.dispose();
      }
    } catch (e) {
      debugPrint('Could not blur album cover: $e');
      return null;
    }
  }
}

/// [track]'s cover as a blurred glow filling its box, its colours scaled by
/// [brightness] and shown at [opacity]. [zoom] enlarges it past the box, which crops the
/// cover's edges away. With no cover the box stays empty.
class BlurredCover extends StatelessWidget {
  final Track track;
  final double brightness;
  final double opacity;
  final double zoom;

  const BlurredCover({
    super.key,
    required this.track,
    this.brightness = 1,
    this.opacity = 1,
    this.zoom = 1,
  });

  @override
  Widget build(BuildContext context) {
    final covers = BlurredCovers.instance;
    return FutureBuilder<ui.Image?>(
      future: covers.forTrack(track),
      initialData: covers.peek(track),
      builder: (context, snapshot) {
        final image = snapshot.data;
        if (image == null) return const SizedBox.expand();
        // Modulating by this colour darkens and fades in the same draw,
        // where a ColorFiltered and an Opacity would each take a pass over
        // the whole window.
        final level = (brightness * 255).round();
        Widget glow = RawImage(
          image: image,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.medium,
          color: Color.fromRGBO(level, level, level, opacity),
          colorBlendMode: BlendMode.modulate,
        );
        if (zoom != 1) {
          glow = ClipRect(
            child: Transform.scale(scale: zoom, child: glow),
          );
        }
        return glow;
      },
    );
  }
}
