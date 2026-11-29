import 'package:flutter/material.dart';

import '../platform/settings_store.dart';
import 'sleeve.dart';

/// Holds the light/dark choice and writes it through to storage.
class ThemeController extends ChangeNotifier {
  final SettingsStore _settings;
  bool _dark;

  ThemeController(this._settings) : _dark = _settings.darkMode;

  bool get isDark => _dark;
  ThemeMode get mode => _dark ? ThemeMode.dark : ThemeMode.light;

  Future<void> toggle() async {
    _dark = !_dark;
    notifyListeners();
    await _settings.setDarkMode(_dark);
  }
}

/// The Sleeve look: Inter and Bricolage Grotesque, rounded pills and
/// panels, Mewsic's orange as the one accent. Glass panels and the blurred
/// cover behind them are widgets ([Glass]), not theme settings.
class AppTheme {
  static ThemeData get dark =>
      _build(Brightness.dark, SleeveColors.dark, TerminalColors.dark);
  static ThemeData get light =>
      _build(Brightness.light, SleeveColors.light, TerminalColors.light);

  static ThemeData _build(
    Brightness brightness,
    SleeveColors s,
    TerminalColors legacy,
  ) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: s.mew,
      onPrimary: s.onMew,
      secondary: s.mew,
      onSecondary: s.onMew,
      tertiary: s.mew,
      onTertiary: s.onMew,
      error: brightness == Brightness.dark
          ? const Color(0xFFF2877F)
          : const Color(0xFFB3261E),
      onError: brightness == Brightness.dark ? s.ink : Colors.white,
      surface: s.ink,
      onSurface: s.text,
      onSurfaceVariant: s.dim,
      surfaceContainerLowest: s.ink,
      surfaceContainerLow: s.surface,
      surfaceContainer: s.surface,
      surfaceContainerHigh: s.surface,
      surfaceContainerHighest: s.raised,
      outline: s.line,
      outlineVariant: s.line,
      inverseSurface: s.text,
      onInverseSurface: s.ink,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    const pill = StadiumBorder();
    RoundedRectangleBorder rounded(double radius, {bool outlined = false}) =>
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: outlined ? BorderSide(color: s.line) : BorderSide.none,
        );
    final quietOverlay = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.isEmpty ? null : s.hover,
    );
    const buttonPadding = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    );
    final buttonText = WidgetStatePropertyAll(
      sleeveBody(14, weight: FontWeight.w600),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: kBodyFont,
    );

    // Sizes match what each slot was before the redesign, so screens that
    // have not been rebuilt yet keep their layout; they move to the Sleeve
    // scale as each screen is redone.
    return base.copyWith(
      scaffoldBackgroundColor: s.ink,
      canvasColor: s.ink,
      dividerColor: s.line,
      hoverColor: s.hover,
      focusColor: s.hover,
      highlightColor: s.hover,
      splashColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      extensions: [s, legacy],
      textTheme: base.textTheme.copyWith(
        displayLarge: sleeveDisplay(32, color: s.text),
        displayMedium: sleeveDisplay(28, color: s.text),
        displaySmall: sleeveDisplay(24, color: s.text),
        headlineLarge: sleeveDisplay(22, color: s.text),
        headlineMedium: sleeveDisplay(
          20,
          weight: FontWeight.w700,
          color: s.text,
        ),
        headlineSmall: sleeveDisplay(
          16,
          weight: FontWeight.w700,
          color: s.text,
        ),
        titleLarge: sleeveBody(16, weight: FontWeight.w600, color: s.text),
        titleMedium: sleeveBody(14, weight: FontWeight.w600, color: s.text),
        titleSmall: sleeveBody(13, weight: FontWeight.w500, color: s.text),
        bodyLarge: sleeveBody(13, color: s.text),
        bodyMedium: sleeveBody(13, color: s.text),
        bodySmall: sleeveBody(12, color: s.dim),
        labelLarge: sleeveBody(13, weight: FontWeight.w500, color: s.text),
        labelMedium: sleeveBody(12, weight: FontWeight.w500, color: s.text),
        labelSmall: sleeveBody(11, weight: FontWeight.w500, color: s.dim),
      ),
      dividerTheme: DividerThemeData(color: s.line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(pill),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.disabled) ? s.raised : s.mew,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.disabled) ? s.dim : s.onMew,
          ),
          overlayColor: WidgetStatePropertyAll(s.onMew.withValues(alpha: 0.08)),
          textStyle: buttonText,
          padding: buttonPadding,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(pill),
          side: WidgetStatePropertyAll(BorderSide(color: s.line)),
          backgroundColor: WidgetStatePropertyAll(s.hover),
          foregroundColor: WidgetStatePropertyAll(s.text),
          overlayColor: quietOverlay,
          textStyle: buttonText,
          padding: buttonPadding,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(pill),
          foregroundColor: WidgetStatePropertyAll(s.mew),
          overlayColor: quietOverlay,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(CircleBorder()),
          overlayColor: quietOverlay,
        ),
      ),
      cardTheme: CardThemeData(
        color: s.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: rounded(20),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.4),
        shape: rounded(16, outlined: true),
        textStyle: sleeveBody(14, color: s.text),
        labelTextStyle: WidgetStatePropertyAll(
          sleeveBody(14, color: s.text),
        ),
        menuPadding: const EdgeInsets.all(6),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(s.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.4),
          ),
          shape: WidgetStatePropertyAll(rounded(16, outlined: true)),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: rounded(28),
        titleTextStyle: sleeveDisplay(22, weight: FontWeight.w700, color: s.text),
        contentTextStyle: sleeveBody(14, color: s.soft),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: s.text,
        contentTextStyle: sleeveBody(14, weight: FontWeight.w500, color: s.ink),
        actionTextColor: s.mew,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        shape: rounded(16),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: s.text,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: sleeveBody(12, weight: FontWeight.w500, color: s.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: s.hover,
        labelStyle: sleeveBody(14, color: s.dim),
        floatingLabelStyle: sleeveBody(14, color: s.mew),
        hintStyle: sleeveBody(14, color: s.dim),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: s.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: s.line),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: s.line.withValues(alpha: 0.5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: s.mew, width: 1.5),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: s.mew,
        selectionColor: s.mew.withValues(alpha: 0.3),
        selectionHandleColor: s.mew,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(3),
        thumbColor: WidgetStatePropertyAll(s.line),
        crossAxisMargin: 2,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: s.mew,
        linearTrackColor: s.line,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: s.text,
        inactiveTrackColor: s.line,
        disabledActiveTrackColor: s.line,
        disabledInactiveTrackColor: s.line,
        thumbColor: s.text,
        trackShape: const RoundedRectSliderTrackShape(),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 6,
          elevation: 0,
          pressedElevation: 0,
        ),
        overlayShape: SliderComponentShape.noOverlay,
        overlayColor: Colors.transparent,
        padding: EdgeInsets.zero,
        showValueIndicator: ShowValueIndicator.never,
      ),
    );
  }
}

/// The pre-redesign token names, kept so screens that have not been rebuilt
/// yet still compile and pick up Sleeve colours. Each maps onto the Sleeve
/// palette; new code reads [SleeveColors] instead, and this goes once the
/// last screen has moved over.
class TerminalColors extends ThemeExtension<TerminalColors> {
  /// Scaffold, panels and sidebar: one flat ground.
  final Color background;

  /// Mini player, menus, tooltips.
  final Color surfaceRaised;

  /// Selected nav item, menu highlight, the queue toggle's fill.
  final Color selection;
  final Color hover;

  /// Background of the row that is currently playing.
  final Color playingRow;

  /// Panel borders and dividers.
  final Color border;

  /// Outlined buttons and the empty part of progress/volume lines.
  final Color borderStrong;

  final Color text;
  final Color text2;
  final Color textDim;

  /// Track numbers only; decorative, so it may sit below contrast minimums.
  final Color textFaint;
  final Color accent;

  /// The playing marker and the PLAYING status badge.
  final Color ok;

  /// Key names in the status line.
  final Color key;

  /// Ground for a cover that has no art.
  final Color artPlaceholder;

  /// Rotating tints for album tiles without art.
  final List<Color> albumTints;

  const TerminalColors({
    required this.background,
    required this.surfaceRaised,
    required this.selection,
    required this.hover,
    required this.playingRow,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.text2,
    required this.textDim,
    required this.textFaint,
    required this.accent,
    required this.ok,
    required this.key,
    required this.artPlaceholder,
    required this.albumTints,
  });

  // Opaque stand-ins where the Sleeve token is translucent (hover, the
  // playing row): the old widgets paint these as solid fills.
  static const dark = TerminalColors(
    background: Color(0xFF0F0E13), // ink
    surfaceRaised: Color(0xFF1A1920), // surface
    selection: Color(0xFF24222B), // raised
    hover: Color(0xFF1C1B22), // hover over ink
    playingRow: Color(0xFF35221F), // mewSoft over ink
    border: Color(0xFF2A2932),
    borderStrong: Color(0xFF34323D), // line
    text: Color(0xFFF3F1F6),
    text2: Color(0xFFD6D3DC), // soft
    textDim: Color(0xFFA7A3B3), // dim
    textFaint: Color(0xFF8A8693), // faint
    accent: Color(0xFFFF8A5B), // mew
    ok: Color(0xFFFF8A5B), // what is playing is marked in mew
    key: Color(0xFFD6D3DC),
    artPlaceholder: Color(0xFF24222B),
    albumTints: [
      Color(0xFFEBCB9F),
      Color(0xFFF2994A),
      Color(0xFFC8E04A),
      Color(0xFF8FD3DB),
      Color(0xFFE3B23C),
    ],
  );

  static const light = TerminalColors(
    background: Color(0xFFF7F6F9), // ink
    surfaceRaised: Color(0xFFFFFFFF), // surface
    selection: Color(0xFFEEECF2), // raised
    hover: Color(0xFFEFEEF2), // hover over ink
    playingRow: Color(0xFFF1E1DE), // mewSoft over ink
    border: Color(0xFFDEDBE5), // line
    borderStrong: Color(0xFFC9C5D1),
    text: Color(0xFF17151C),
    text2: Color(0xFF2E2B36), // soft
    textDim: Color(0xFF5F5A6B), // dim
    textFaint: Color(0xFF6E6979), // faint
    accent: Color(0xFFC4481A), // mew
    ok: Color(0xFFC4481A),
    key: Color(0xFF2E2B36),
    artPlaceholder: Color(0xFFEEECF2),
    albumTints: [
      Color(0xFF1F6E7A),
      Color(0xFFB4562A),
      Color(0xFF5E7A1F),
      Color(0xFF7A4A8C),
      Color(0xFF9A6A12),
    ],
  );

  static TerminalColors of(BuildContext context) =>
      Theme.of(context).extension<TerminalColors>()!;

  @override
  TerminalColors copyWith({
    Color? background,
    Color? surfaceRaised,
    Color? selection,
    Color? hover,
    Color? playingRow,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? text2,
    Color? textDim,
    Color? textFaint,
    Color? accent,
    Color? ok,
    Color? key,
    Color? artPlaceholder,
    List<Color>? albumTints,
  }) => TerminalColors(
    background: background ?? this.background,
    surfaceRaised: surfaceRaised ?? this.surfaceRaised,
    selection: selection ?? this.selection,
    hover: hover ?? this.hover,
    playingRow: playingRow ?? this.playingRow,
    border: border ?? this.border,
    borderStrong: borderStrong ?? this.borderStrong,
    text: text ?? this.text,
    text2: text2 ?? this.text2,
    textDim: textDim ?? this.textDim,
    textFaint: textFaint ?? this.textFaint,
    accent: accent ?? this.accent,
    ok: ok ?? this.ok,
    key: key ?? this.key,
    artPlaceholder: artPlaceholder ?? this.artPlaceholder,
    albumTints: albumTints ?? this.albumTints,
  );

  @override
  TerminalColors lerp(TerminalColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return TerminalColors(
      background: l(background, other.background),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      selection: l(selection, other.selection),
      hover: l(hover, other.hover),
      playingRow: l(playingRow, other.playingRow),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      text: l(text, other.text),
      text2: l(text2, other.text2),
      textDim: l(textDim, other.textDim),
      textFaint: l(textFaint, other.textFaint),
      accent: l(accent, other.accent),
      ok: l(ok, other.ok),
      key: l(key, other.key),
      artPlaceholder: l(artPlaceholder, other.artPlaceholder),
      albumTints: [
        for (var i = 0; i < albumTints.length; i++)
          l(albumTints[i], other.albumTints[i]),
      ],
    );
  }
}

/// Paints a slider's track the way the mockups draw it in box characters:
/// the played part as a heavy `━` line in the active colour, the rest as a
/// light `─` line in the inactive one. Square ends, no thumb.
class BoxCharTrackShape extends SliderTrackShape {
  const BoxCharTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight ?? 3;
    final top = offset.dy + (parentBox.size.height - height) / 2;
    return Rect.fromLTWH(offset.dx, top, parentBox.size.width, height);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    paintBoxCharLine(
      context.canvas,
      rect,
      fraction: rect.width == 0 ? 0 : (thumbCenter.dx - rect.left) / rect.width,
      done: (isEnabled
          ? sliderTheme.activeTrackColor
          : sliderTheme.disabledActiveTrackColor)!,
      rest: (isEnabled
          ? sliderTheme.inactiveTrackColor
          : sliderTheme.disabledInactiveTrackColor)!,
    );
  }
}

/// Draws a `━━━━───` progress line across [rect], filled to [fraction]. The
/// heavy part takes the rect's full height; the light part a third of it.
void paintBoxCharLine(
  Canvas canvas,
  Rect rect, {
  required double fraction,
  required Color done,
  required Color rest,
}) {
  final f = fraction.clamp(0.0, 1.0);
  final split = rect.left + rect.width * f;
  final thin = (rect.height / 3).clamp(1.0, rect.height);
  canvas.drawRect(
    Rect.fromLTRB(split, rect.center.dy - thin / 2, rect.right,
        rect.center.dy + thin / 2),
    Paint()..color = rest,
  );
  canvas.drawRect(
    Rect.fromLTRB(rect.left, rect.top, split, rect.bottom),
    Paint()..color = done,
  );
}

/// mm:ss, or h:mm:ss for anything over an hour.
String formatDuration(Duration? d) {
  if (d == null) return '--:--';
  final total = d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}
