import 'dart:ui' as ui;

import 'package:custom_music_player/ui/album_palette.dart';
import 'package:custom_music_player/ui/sleeve.dart';
import 'package:custom_music_player/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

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

  testWidgets('both themes carry both palettes', (tester) async {
    for (final theme in [AppTheme.dark, AppTheme.light]) {
      expect(theme.extension<SleeveColors>(), isNotNull);
      expect(theme.extension<TerminalColors>(), isNotNull);
      expect(theme.textTheme.bodyMedium!.fontFamily, kBodyFont);
      expect(theme.textTheme.displaySmall!.fontFamily, kDisplayFont);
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
