import 'package:flutter/material.dart';

import '../platform/settings_store.dart';
import 'album_palette.dart';
import 'sleeve.dart';

/// Holds the Light / Dark / Auto choice and writes it through to storage.
/// In Auto it follows the system, and tells listeners when the system
/// switches so anything showing the current look can update.
class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  final SettingsStore _settings;
  ThemeMode _mode;

  ThemeController(this._settings)
    : _mode = switch (_settings.themeMode) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      } {
    WidgetsBinding.instance.addObserver(this);
  }

  ThemeMode get mode => _mode;

  /// Whether the app is showing its dark look right now.
  bool get isDark => switch (_mode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
  };

  /// "Light", "Dark" or "Auto", as the controls name the modes.
  static String label(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
    ThemeMode.system => 'Auto',
  };

  static IconData icon(ThemeMode mode) => switch (mode) {
    ThemeMode.light => Icons.light_mode_rounded,
    ThemeMode.dark => Icons.dark_mode_rounded,
    ThemeMode.system => Icons.brightness_auto_rounded,
  };

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await _settings.setThemeMode(switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  /// Light, then Dark, then Auto, for a single button with no room for
  /// three.
  Future<void> cycle() => setMode(switch (_mode) {
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
    ThemeMode.system => ThemeMode.light,
  });

  @override
  void didChangePlatformBrightness() {
    if (_mode == ThemeMode.system) notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// The Sleeve look: Inter and Bricolage Grotesque, rounded pills and
/// panels, Mewsic's orange as the one accent. Glass panels and the blurred
/// cover behind them are widgets ([Glass]), not theme settings.
class AppTheme {
  static ThemeData get dark => _build(Brightness.dark, SleeveColors.dark);
  static ThemeData get light => _build(Brightness.light, SleeveColors.light);

  /// The theme inside Now Playing, in either mode: light text on the
  /// album's deep [AlbumPalette.background], with its accent standing in
  /// for Mewsic's orange. Hovers and rules are translucent white so they
  /// read on any album colour.
  ///
  /// The same palette always gets the same [ThemeData] object back. Two
  /// themes built from one palette never compare equal (their
  /// [SleeveColors] extension has no `==`), so [AnimatedTheme] took every
  /// rebuild of an [AlbumTheme] as a new theme and spent 400 ms fading to
  /// it, rebuilding everything under it on every frame -- all through Now
  /// Playing's slide in, among other times.
  static ThemeData forAlbum(AlbumPalette p) {
    final cached = _albumThemes.remove(p);
    if (cached != null) return _albumThemes[p] = cached; // most recent last
    if (_albumThemes.length >= 16) {
      _albumThemes.remove(_albumThemes.keys.first);
    }
    return _albumThemes[p] = _forAlbum(p);
  }

  static final _albumThemes = <AlbumPalette, ThemeData>{};

  static ThemeData _forAlbum(AlbumPalette p) {
    const white = Color(0xFFFFFFFF);
    final sleeve = SleeveColors.dark.copyWith(
      ink: p.background,
      surface: Color.lerp(p.background, white, 0.08),
      raised: Color.lerp(p.background, white, 0.14),
      line: white.withValues(alpha: 0.18),
      text: white,
      soft: white.withValues(alpha: 0.86),
      dim: white.withValues(alpha: 0.72),
      faint: white.withValues(alpha: 0.6),
      mew: p.accent,
      onMew: p.onAccent,
      mewSoft: p.accent.withValues(alpha: 0.18),
      hover: white.withValues(alpha: 0.08),
      glassTop: white.withValues(alpha: 0.16),
      glassBottom: white.withValues(alpha: 0.05),
      glassRim: white.withValues(alpha: 0.2),
      glassHighlight: white.withValues(alpha: 0.36),
    );
    return _build(Brightness.dark, sleeve);
  }

  static ThemeData _build(Brightness brightness, SleeveColors s) {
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

    return base.copyWith(
      scaffoldBackgroundColor: s.ink,
      canvasColor: s.ink,
      dividerColor: s.line,
      hoverColor: s.hover,
      focusColor: s.hover,
      highlightColor: s.hover,
      splashColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      extensions: [s],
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
