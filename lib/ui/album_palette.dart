import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import '../core/models/track.dart';
import '../platform/artwork_store.dart';

/// The colours Now Playing takes from an album's cover: a deep [background]
/// in the cover's main hue, an [accent] for the play button and progress,
/// and [onAccent] for icons drawn on the accent.
///
/// Built so the accent always reads against the background and the icon
/// against the accent, whatever the art: tones are fixed far apart and only
/// hue and colourfulness come from the cover.
@immutable
class AlbumPalette {
  final Color background;
  final Color accent;
  final Color onAccent;

  const AlbumPalette({
    required this.background,
    required this.accent,
    required this.onAccent,
  });

  /// For a track with no cover: a dark ground in Mewsic's own orange.
  static const fallback = AlbumPalette(
    background: Color(0xFF241A1A),
    accent: Color(0xFFFF8A5B),
    onAccent: Color(0xFF1A0F0A),
  );

  /// Tone (CIE L*) of each role. 16 against 82 is a contrast ratio of about
  /// 9:1, and 12 against 82 about 10:1, comfortably past the 4.5:1 that
  /// small text needs.
  static const double _backgroundTone = 16;
  static const double _accentTone = 82;
  static const double _onAccentTone = 12;

  /// A second colour counts as one only this far round the hue wheel from
  /// the first, in degrees; nearer than that it reads as a shade of it.
  static const double _distinctHue = 30;

  /// The album's main colour as a wash for flat panels laid over the glow
  /// behind a page: a middle tone at low strength, the way Mewsic's orange
  /// lies on the playing album's card. A grey cover stays grey.
  Color wash(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final hct = Hct.fromInt(background.toARGB32());
    final chroma = hct.chroma < 6 ? hct.chroma : (hct.chroma * 1.6).clamp(12.0, 40.0);
    return _color(
      hct.hue,
      chroma,
      dark ? 60 : 50,
    ).withValues(alpha: dark ? 0.2 : 0.14);
  }

  /// Reads the palette from encoded image [bytes] (any format the platform
  /// decodes). The cover is shrunk to a few thousand pixels first: plenty to
  /// find its colours, and quick enough to do on the UI isolate.
  static Future<AlbumPalette> fromImageBytes(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 48,
      targetHeight: 48,
    );
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) return fallback;
        return await fromPixels(_opaqueArgb(data));
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  /// Reads the palette from ARGB [pixels].
  static Future<AlbumPalette> fromPixels(List<int> pixels) async {
    if (pixels.isEmpty) return fallback;
    final result = await QuantizerCelebi().quantize(pixels, 64);
    return fromPopulation(result.colorToCount);
  }

  /// Reads the palette from colours and how many pixels each covers.
  static AlbumPalette fromPopulation(Map<int, int> population) {
    if (population.isEmpty) return fallback;

    // Score ranks colours by how much of the cover they cover and how
    // colourful they are, and drops ones too grey to build a palette on.
    // When nothing survives it hands back the fallback we gave it.
    const none = 0;
    final ranked = Score.score(population, desired: 4, fallbackColorARGB: none);
    if (ranked.length == 1 && ranked.first == none) {
      return _neutral(population);
    }

    final base = Hct.fromInt(ranked.first);
    var second = base;
    for (final argb in ranked.skip(1)) {
      final candidate = Hct.fromInt(argb);
      if (_hueDistance(candidate.hue, base.hue) >= _distinctHue) {
        second = candidate;
        break;
      }
    }

    return AlbumPalette(
      background: _color(
        base.hue,
        base.chroma.clamp(8.0, 36.0),
        _backgroundTone,
      ),
      // At least moderately colourful, so an accent taken from a muted
      // cover still looks like a colour and not a grey.
      accent: _color(second.hue, math.max(second.chroma, 32), _accentTone),
      onAccent: _color(base.hue, math.min(base.chroma, 24), _onAccentTone),
    );
  }

  /// A black-and-white or washed-out cover: keep its faint cast, but no
  /// invented colour.
  static AlbumPalette _neutral(Map<int, int> population) {
    final commonest = population.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
    final hct = Hct.fromInt(commonest);
    final chroma = math.min(hct.chroma, 6.0);
    return AlbumPalette(
      background: _color(hct.hue, chroma, _backgroundTone),
      accent: _color(hct.hue, chroma, 90),
      onAccent: _color(hct.hue, chroma, _onAccentTone),
    );
  }

  static Color _color(double hue, double chroma, double tone) =>
      Color(Hct.from(hue, chroma, tone).toInt());

  static double _hueDistance(double a, double b) {
    final d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }

  /// RGBA bytes to ARGB ints, leaving out mostly transparent pixels so the
  /// empty margins of a PNG cover do not count as black.
  static List<int> _opaqueArgb(ByteData rgba) {
    final pixels = <int>[];
    for (var i = 0; i + 3 < rgba.lengthInBytes; i += 4) {
      if (rgba.getUint8(i + 3) < 128) continue;
      pixels.add(
        0xFF000000 |
            rgba.getUint8(i) << 16 |
            rgba.getUint8(i + 1) << 8 |
            rgba.getUint8(i + 2),
      );
    }
    return pixels;
  }

  @override
  bool operator ==(Object other) =>
      other is AlbumPalette &&
      other.background == background &&
      other.accent == accent &&
      other.onAccent == onAccent;

  @override
  int get hashCode => Object.hash(background, accent, onAccent);
}

/// Album palettes, worked out once per cover.
///
/// Tied to the cover future [ArtworkStore] hands out rather than to an album
/// name: the store keeps one future per album and starts a fresh one after a
/// rescan, so a cover that changed on disk gets a fresh palette without this
/// cache needing to be told.
class AlbumPalettes {
  static final instance = AlbumPalettes();

  final _byCover = Expando<Future<AlbumPalette>>('album palette');
  final _ready = Expando<AlbumPalette>('album palette, worked out');

  /// The palette if it has already been worked out, so a page can take the
  /// album's colours on its first frame instead of fading to them from the
  /// fallback.
  AlbumPalette? peek(Track track) =>
      _ready[ArtworkStore.instance.forTrack(track)];

  Future<AlbumPalette> forTrack(Track track) {
    final cover = ArtworkStore.instance.forTrack(track);
    return _byCover[cover] ??= _read(cover).then((palette) {
      _ready[cover] = palette;
      return palette;
    });
  }

  static Future<AlbumPalette> _read(Future<Uint8List?> cover) async {
    try {
      final bytes = await cover;
      if (bytes == null) return AlbumPalette.fallback;
      return await AlbumPalette.fromImageBytes(bytes);
    } catch (e) {
      debugPrint('Could not read album colours: $e');
      return AlbumPalette.fallback;
    }
  }
}
