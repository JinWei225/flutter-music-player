import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The face for page titles, section headings and lyrics.
const String kDisplayFont = 'BricolageGrotesque';

/// The face for everything else: song titles, artists, controls.
const String kBodyFont = 'Inter';

/// Body text at [size] in Inter.
///
/// Both faces are bundled as variable fonts. Flutter moves a variable font's
/// weight axis to match [TextStyle.fontWeight] on its own, so these styles
/// deliberately set no `fontVariations`: a pinned `wght` (or `opsz`) would be
/// inherited by every child style and override the weight or size that child
/// asks for, turning `fontWeight: FontWeight.w700` back into regular.
TextStyle sleeveBody(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  double height = 1.45,
}) => TextStyle(
  fontFamily: kBodyFont,
  fontSize: size,
  height: height,
  fontWeight: weight,
  color: color,
);

/// Display text at [size] in Bricolage Grotesque, set tight the way large
/// type wants to be.
TextStyle sleeveDisplay(
  double size, {
  FontWeight weight = FontWeight.w800,
  Color? color,
  double height = 1.1,
}) => TextStyle(
  fontFamily: kDisplayFont,
  fontSize: size,
  height: height,
  fontWeight: weight,
  letterSpacing: size >= 24 ? -0.025 * size : -0.01 * size,
  color: color,
);

/// The Sleeve palette, read by name rather than hard-coded per widget.
///
/// The library's chrome is quiet and takes Mewsic's own orange ([mew]); the
/// colour of a playing album comes from [AlbumPalette], not from here.
class SleeveColors extends ThemeExtension<SleeveColors> {
  /// The ground behind everything.
  final Color ink;

  /// Opaque panels: menus, dialogs, sheets.
  final Color surface;

  /// A step up from [surface]: selected segments, artwork placeholders.
  final Color raised;

  /// Dividers and hairlines on opaque surfaces.
  final Color line;

  final Color text;

  /// Secondary text that still has to read easily: nav labels, menu items.
  final Color soft;

  /// Artists, durations, counts.
  final Color dim;

  /// Track numbers and section labels.
  final Color faint;

  /// Mewsic's accent: primary buttons, the selected nav item, what is
  /// playing.
  final Color mew;

  /// Text and icons on a [mew] fill.
  final Color onMew;

  /// The playing row and the selected nav item's fill.
  final Color mewSoft;

  /// Hovered rows and quiet buttons.
  final Color hover;

  /// Laid over the blurred cover behind the library so text keeps its
  /// contrast whatever the art is: strong enough that a white cover behind
  /// dark mode, or a black one behind light mode, still leaves the text
  /// readable.
  final Color veil;

  /// How strongly the blurred cover shows through [veil].
  final double ambientOpacity;

  /// How bright the blurred cover may get, as a fraction of full: dark mode
  /// dims a pale cover so it cannot wash out light text.
  final double ambientCeiling;

  /// Glass panels: a light-to-clear wash from [glassTop] to [glassBottom]
  /// over the blurred backdrop, a [glassRim] outline and a [glassHighlight]
  /// sheen along the top edge.
  final Color glassTop;
  final Color glassBottom;
  final Color glassRim;
  final Color glassHighlight;

  /// Rotating tints for album tiles that have no cover.
  final List<Color> placeholderTints;

  const SleeveColors({
    required this.ink,
    required this.surface,
    required this.raised,
    required this.line,
    required this.text,
    required this.soft,
    required this.dim,
    required this.faint,
    required this.mew,
    required this.onMew,
    required this.mewSoft,
    required this.hover,
    required this.veil,
    required this.ambientOpacity,
    required this.ambientCeiling,
    required this.glassTop,
    required this.glassBottom,
    required this.glassRim,
    required this.glassHighlight,
    required this.placeholderTints,
  });

  static const dark = SleeveColors(
    ink: Color(0xFF0F0E13),
    surface: Color(0xFF1A1920),
    raised: Color(0xFF24222B),
    line: Color(0xFF34323D),
    text: Color(0xFFF3F1F6),
    soft: Color(0xFFD6D3DC),
    dim: Color(0xFFB2AEBD),
    faint: Color(0xFFA7A3B3),
    mew: Color(0xFFFF8A5B),
    onMew: Color(0xFF1A0F0A),
    mewSoft: Color(0x29FF8A5B),
    hover: Color(0x12FFFFFF),
    veil: Color(0xB80F0E13),
    ambientOpacity: 0.6,
    ambientCeiling: 0.5,
    glassTop: Color(0x17FFFFFF),
    glassBottom: Color(0x08FFFFFF),
    glassRim: Color(0x29FFFFFF),
    glassHighlight: Color(0x47FFFFFF),
    placeholderTints: [
      Color(0xFFEBCB9F),
      Color(0xFFF2994A),
      Color(0xFFC8E04A),
      Color(0xFF8FD3DB),
      Color(0xFFE3B23C),
    ],
  );

  static const light = SleeveColors(
    ink: Color(0xFFF7F6F9),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEEECF2),
    line: Color(0xFFDEDBE5),
    text: Color(0xFF17151C),
    soft: Color(0xFF2E2B36),
    dim: Color(0xFF55505F),
    faint: Color(0xFF5F5A6B),
    // Darker than the dark theme's orange so white text on it still reads.
    mew: Color(0xFFC4481A),
    onMew: Color(0xFFFFFFFF),
    mewSoft: Color(0x1FC4481A),
    hover: Color(0x0D17151C),
    veil: Color(0xBDF7F6F9),
    ambientOpacity: 0.5,
    ambientCeiling: 1,
    glassTop: Color(0xA3FFFFFF),
    glassBottom: Color(0x5CFFFFFF),
    glassRim: Color(0xE6FFFFFF),
    glassHighlight: Color(0xFFFFFFFF),
    placeholderTints: [
      Color(0xFF1F6E7A),
      Color(0xFFB4562A),
      Color(0xFF5E7A1F),
      Color(0xFF7A4A8C),
      Color(0xFF9A6A12),
    ],
  );

  static SleeveColors of(BuildContext context) =>
      Theme.of(context).extension<SleeveColors>()!;

  @override
  SleeveColors copyWith({
    Color? ink,
    Color? surface,
    Color? raised,
    Color? line,
    Color? text,
    Color? soft,
    Color? dim,
    Color? faint,
    Color? mew,
    Color? onMew,
    Color? mewSoft,
    Color? hover,
    Color? veil,
    double? ambientOpacity,
    double? ambientCeiling,
    Color? glassTop,
    Color? glassBottom,
    Color? glassRim,
    Color? glassHighlight,
    List<Color>? placeholderTints,
  }) => SleeveColors(
    ink: ink ?? this.ink,
    surface: surface ?? this.surface,
    raised: raised ?? this.raised,
    line: line ?? this.line,
    text: text ?? this.text,
    soft: soft ?? this.soft,
    dim: dim ?? this.dim,
    faint: faint ?? this.faint,
    mew: mew ?? this.mew,
    onMew: onMew ?? this.onMew,
    mewSoft: mewSoft ?? this.mewSoft,
    hover: hover ?? this.hover,
    veil: veil ?? this.veil,
    ambientOpacity: ambientOpacity ?? this.ambientOpacity,
    ambientCeiling: ambientCeiling ?? this.ambientCeiling,
    glassTop: glassTop ?? this.glassTop,
    glassBottom: glassBottom ?? this.glassBottom,
    glassRim: glassRim ?? this.glassRim,
    glassHighlight: glassHighlight ?? this.glassHighlight,
    placeholderTints: placeholderTints ?? this.placeholderTints,
  );

  @override
  SleeveColors lerp(SleeveColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SleeveColors(
      ink: l(ink, other.ink),
      surface: l(surface, other.surface),
      raised: l(raised, other.raised),
      line: l(line, other.line),
      text: l(text, other.text),
      soft: l(soft, other.soft),
      dim: l(dim, other.dim),
      faint: l(faint, other.faint),
      mew: l(mew, other.mew),
      onMew: l(onMew, other.onMew),
      mewSoft: l(mewSoft, other.mewSoft),
      hover: l(hover, other.hover),
      veil: l(veil, other.veil),
      ambientOpacity:
          ambientOpacity + (other.ambientOpacity - ambientOpacity) * t,
      ambientCeiling:
          ambientCeiling + (other.ambientCeiling - ambientCeiling) * t,
      glassTop: l(glassTop, other.glassTop),
      glassBottom: l(glassBottom, other.glassBottom),
      glassRim: l(glassRim, other.glassRim),
      glassHighlight: l(glassHighlight, other.glassHighlight),
      placeholderTints: [
        for (var i = 0; i < placeholderTints.length; i++)
          l(placeholderTints[i], other.placeholderTints[i]),
      ],
    );
  }
}

/// A frosted-glass panel: whatever is behind it is blurred and its colours
/// lifted, then washed with a light gradient, outlined with a light rim and
/// given a soft sheen along the top.
///
/// It only reads as glass over something with colour in it -- the blurred
/// cover behind the library, album art scrolling underneath -- so place it
/// over content rather than over a flat ground.
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Replaces the theme's wash, for glass tinted by an album's colour
  /// (the mini player) or glass that always sits on a dark album backdrop
  /// (Now Playing). The wash runs from [tint] to a fainter copy of it.
  final Color? tint;

  /// Replaces the theme's rim colour, for the same cases as [tint].
  final Color? rim;

  /// Blur radius, as a standard deviation in logical pixels.
  final double blur;

  const Glass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding,
    this.tint,
    this.rim,
    this.blur = 24,
  });

  @override
  Widget build(BuildContext context) {
    final c = SleeveColors.of(context);
    final top = tint ?? c.glassTop;
    final bottom = tint == null
        ? c.glassBottom
        : top.withValues(alpha: top.a * 0.4);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          inner: _saturate,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [top, bottom],
            ),
            border: Border.all(color: rim ?? c.glassRim),
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            // The sheen: light gathered along the top edge, gone by a fifth
            // of the way down. Painted under the content so it never washes
            // out text that sits near the top.
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: const Alignment(0, -0.6),
                colors: [
                  c.glassHighlight.withValues(alpha: c.glassHighlight.a * 0.35),
                  c.glassHighlight.withValues(alpha: 0),
                ],
              ),
            ),
            position: DecorationPosition.background,
            child: padding == null
                ? child
                : Padding(padding: padding!, child: child),
          ),
        ),
      ),
    );
  }

  /// Lifts the saturation of what shows through by 80%, so colour behind
  /// the glass glows rather than greys out under the blur.
  static final ui.ColorFilter _saturate = () {
    const s = 1.8;
    const r = 0.2126 * (1 - s);
    const g = 0.7152 * (1 - s);
    const b = 0.0722 * (1 - s);
    return const ui.ColorFilter.matrix(<double>[
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0, //
      r, g, b + s, 0, 0, //
      0, 0, 0, 1, 0, //
    ]);
  }();
}
