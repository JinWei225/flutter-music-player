import 'dart:ui' as ui;

import 'package:custom_music_player/platform/settings_store.dart';
import 'package:custom_music_player/ui/pages/all_songs_page.dart';
import 'package:custom_music_player/ui/album_palette.dart';
import 'package:custom_music_player/ui/sleeve.dart';
import 'package:custom_music_player/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) => Contrast.ratioOfTones(
  Hct.fromInt(a.toARGB32()).tone,
  Hct.fromInt(b.toARGB32()).tone,
);

double hue(Color c) => Hct.fromInt(c.toARGB32()).hue;

double hueDistance(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// [count] pixels of each colour, in a shuffled-enough order.
List<int> pixels(Map<int, int> counts) => [
  for (final e in counts.entries) ...List.filled(e.value, e.key),
];

void expectReadable(AlbumPalette p) {
  expect(contrast(p.accent, p.background), greaterThanOrEqualTo(4.5));
  expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
}

void main() {
  group('AlbumPalette', () {
    test('a teal cover with a sand sun: teal ground, sand accent', () async {
      // The Saltwater Hymns stand-in from the mockups.
      final p = await AlbumPalette.fromPixels(
        pixels({0xFF17444D: 1400, 0xFF2A7480: 400, 0xFFEBCB9F: 300}),
      );
      expect(
        hueDistance(hue(p.background), hue(const Color(0xFF17444D))),
        lessThan(20),
      );
      expect(
        hueDistance(hue(p.accent), hue(const Color(0xFFEBCB9F))),
        lessThan(20),
      );
      expect(Hct.fromInt(p.background.toARGB32()).tone, closeTo(16, 1));
      expectReadable(p);
    });

    test('a single-colour cover takes its accent from the same hue', () async {
      final p = await AlbumPalette.fromPixels(pixels({0xFFE0457B: 2000}));
      expect(hueDistance(hue(p.accent), hue(p.background)), lessThan(15));
      expectReadable(p);
    });

    test('a black-and-white cover gets no invented colour', () async {
      final p = await AlbumPalette.fromPixels(
        pixels({0xFF111111: 1200, 0xFFEEEEEE: 600, 0xFF777777: 300}),
      );
      for (final c in [p.background, p.accent, p.onAccent]) {
        expect(Hct.fromInt(c.toARGB32()).chroma, lessThanOrEqualTo(7));
      }
      expectReadable(p);
    });

    test('no pixels falls back to Mewsic orange', () async {
      expect(await AlbumPalette.fromPixels(const []), AlbumPalette.fallback);
      expectReadable(AlbumPalette.fallback);
    });

    test('reads an encoded image', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 64, 64),
        Paint()..color = const Color(0xFF2C1838),
      );
      canvas.drawCircle(
        const Offset(32, 20),
        10,
        Paint()..color = const Color(0xFFF2994A),
      );
      final image = await recorder.endRecording().toImage(64, 64);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      final p = await AlbumPalette.fromImageBytes(png!.buffer.asUint8List());
      expect(
        hueDistance(hue(p.background), hue(const Color(0xFF2C1838))),
        lessThan(20),
      );
      expectReadable(p);
    });
  });

  group('SleeveColors', () {
    for (final (name, s) in [
      ('dark', SleeveColors.dark),
      ('light', SleeveColors.light),
    ]) {
      test('$name text tokens are readable on the ground', () {
        for (final c in [s.text, s.soft, s.dim, s.faint]) {
          expect(contrast(c, s.ink), greaterThanOrEqualTo(4.5));
          expect(contrast(c, s.surface), greaterThanOrEqualTo(4.5));
        }
        expect(contrast(s.onMew, s.mew), greaterThanOrEqualTo(4.5));
        expect(contrast(s.mew, s.ink), greaterThanOrEqualTo(3));
      });
    }
  });

  test('text stays readable over the worst cover behind glass', () {
    // A pure white cover behind dark mode, a pure black one behind light
    // mode: the blurred glow at its brightest, under the veil, then the
    // top of a glass panel's wash.
    for (final (s, cover) in [
      (SleeveColors.dark, const Color(0xFFFFFFFF)),
      (SleeveColors.light, const Color(0xFF000000)),
    ]) {
      final glow = Color.from(
        alpha: s.ambientOpacity,
        red: cover.r * s.ambientCeiling,
        green: cover.g * s.ambientCeiling,
        blue: cover.b * s.ambientCeiling,
      );
      final backdrop = Color.alphaBlend(s.veil, Color.alphaBlend(glow, s.ink));
      final glass = Color.alphaBlend(s.glassTop, backdrop);
      for (final ground in [backdrop, glass]) {
        for (final c in [s.text, s.soft, s.dim, s.faint]) {
          expect(contrast(c, ground), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  test('a theme saved before Auto existed carries over', () async {
    SharedPreferences.setMockInitialValues({'ui.darkMode': false});
    final settings = await SettingsStore.open();
    expect(settings.themeMode, 'light');
    await settings.setThemeMode('system');
    expect(settings.themeMode, 'system');
  });

  testWidgets('every theme carries the Sleeve palette and faces', (
    tester,
  ) async {
    final album = AppTheme.forAlbum(AlbumPalette.fallback);
    for (final theme in [AppTheme.dark, AppTheme.light, album]) {
      expect(theme.extension<SleeveColors>(), isNotNull);
      expect(theme.textTheme.bodyMedium!.fontFamily, kBodyFont);
      expect(theme.textTheme.displaySmall!.fontFamily, kDisplayFont);
    }
  });

  test('the album theme swaps the accent and stays readable', () {
    for (final p in [
      AlbumPalette.fallback,
      const AlbumPalette(
        background: Color(0xFF0F2E34),
        accent: Color(0xFFEBCB9F),
        onAccent: Color(0xFF1B1A16),
      ),
    ]) {
      final s = AppTheme.forAlbum(p).extension<SleeveColors>()!;
      expect(s.mew, p.accent);
      expect(s.onMew, p.onAccent);
      expect(contrast(s.text, p.background), greaterThanOrEqualTo(4.5));
      // dim and faint are translucent white: judge them as they land.
      for (final c in [s.dim, s.faint]) {
        final landed = Color.alphaBlend(c, p.background);
        expect(contrast(landed, p.background), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('theme text styles leave the weight axis free', (tester) async {
    // A pinned wght variation is inherited by child styles and overrides
    // their fontWeight, so bold text set the ordinary way renders regular.
    for (final theme in [AppTheme.dark, AppTheme.light]) {
      final t = theme.textTheme;
      for (final style in [t.displaySmall, t.titleLarge, t.bodyMedium]) {
        expect(style!.fontVariations, isNull);
      }
    }
  });

  test('the A–Z rail files names under their first letter', () {
    expect(railLetter('ABCD'), 'A');
    expect(railLetter('bratty'), 'B');
    expect(railLetter('  Ébène'), 'É');
    expect(railLetter('1, 3, 2'), '#');
    expect(railLetter('24HRS'), '#');
    expect(railLetter(''), '#');
  });

  testWidgets('Glass blurs what is behind it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: Glass(child: Text('Glass Harbour'))),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Glass Harbour'), findsOneWidget);
  });
}
