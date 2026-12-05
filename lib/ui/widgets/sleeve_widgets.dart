import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../album_palette.dart';
import '../blurred_cover.dart';
import '../sleeve.dart';

/// A rounded action button: the [primary] one is filled with Mewsic's
/// orange, the others are quiet glass-like pills.
class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;

  /// Taller on a phone so the button is a comfortable thumb target.
  final double minHeight;

  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.minHeight = 40,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final fg = primary ? s.onMew : s.text;
    const shape = StadiumBorder();

    return Material(
      color: primary ? s.mew : s.hover,
      shape: primary ? shape : StadiumBorder(side: BorderSide(color: s.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        hoverColor: primary
            ? s.onMew.withValues(alpha: 0.08)
            : s.text.withValues(alpha: 0.06),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          // Squeezed narrower than the icon and its padding, the button
          // drops the icon rather than overflowing.
          child: LayoutBuilder(
            builder: (context, box) {
              final roomy = box.maxWidth >= 96;
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: roomy ? 18 : 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null && roomy) ...[
                      Icon(icon, size: 18, color: fg),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sleeveBody(
                          14,
                          weight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A page's big title with an optional line under it, as at the top of
/// Songs and Albums.
class PageTitle extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Smaller, for a phone.
  final bool compact;

  const PageTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sleeveDisplay(compact ? 32 : 40, color: s.text),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sleeveBody(14, color: s.dim),
          ),
        ],
      ],
    );
  }
}

/// The small capitals over a column or a group: TITLE, UP NEXT, ALBUM.
TextStyle sectionLabelStyle(BuildContext context) => sleeveBody(
  11,
  weight: FontWeight.w600,
  color: SleeveColors.of(context).faint,
).copyWith(letterSpacing: 0.8);

/// Three bars in Mewsic's orange that mark the song that is playing.
class PlayingBars extends StatelessWidget {
  final double height;
  final Color? color;

  const PlayingBars({super.key, this.height = 14, this.color});

  @override
  Widget build(BuildContext context) {
    final fill = color ?? SleeveColors.of(context).mew;
    Widget bar(double f) => Container(
      width: 3,
      height: height * f,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Semantics(
      label: 'Now playing',
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [bar(0.6), bar(1), bar(0.4)],
        ),
      ),
    );
  }
}

/// A thin rounded progress line, filled to [fraction].
class ProgressLine extends StatelessWidget {
  final double fraction;
  final double height;
  final Color? color;
  final Color? track;

  const ProgressLine({
    super.key,
    required this.fraction,
    this.height = 3,
    this.color,
    this.track,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final radius = BorderRadius.circular(height);
    return Container(
      height: height,
      decoration: BoxDecoration(color: track ?? s.line, borderRadius: radius),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: fraction.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            color: color ?? s.mew,
            borderRadius: radius,
          ),
        ),
      ),
    );
  }
}

/// A soft glow of the playing song's cover behind [child]: the cover
/// blurred far past recognition, under a veil that keeps text readable.
/// This is what the glass panels in front of it bend.
///
/// With nothing playing, or a song with no cover, the ground stays plain.
class AmbientBackdrop extends StatelessWidget {
  final Widget child;

  const AmbientBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final track = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: s.ink),
        RepaintBoundary(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 600),
            child: track == null
                ? const SizedBox.expand(key: ValueKey('none'))
                : BlurredCover(
                    key: ValueKey(track.albumKey),
                    track: track,
                    brightness: s.ambientCeiling,
                    opacity: s.ambientOpacity,
                    zoom: 1.4,
                  ),
          ),
        ),
        ColoredBox(color: s.veil),
        child,
      ],
    );
  }
}

/// A flat panel washed with the playing album's colour, laid straight over
/// the glow behind the page the way the playing album's card is. It takes
/// the place of glass everywhere but the search pill and the player bar:
/// nothing behind it is blurred, so it costs one rounded fill to draw.
///
/// The wash follows the song, fading to the next album's colour; with
/// nothing playing it is the theme's own faint wash. [color] replaces it,
/// for a highlight such as the playing artist's card or a panel that needs
/// a fill of its own; [colorOf] washes it with another album's colour, as
/// on an album's own page; [lifted] lightens the panel a step, for hover.
class Panel extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? color;

  /// A track of the album whose colour to take in place of the playing
  /// one's.
  final Track? colorOf;

  final bool lifted;

  const Panel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding,
    this.color,
    this.colorOf,
    this.lifted = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final fixed = color;
    if (fixed != null) return _fill(s, fixed);
    final track =
        colorOf ??
        context.select<PlayerModel, Track?>((p) => p.currentTrack);
    if (track == null) return _fill(s, s.glassTop);
    final brightness = Theme.of(context).brightness;
    final palettes = AlbumPalettes.instance;
    return FutureBuilder<AlbumPalette>(
      future: palettes.forTrack(track),
      initialData: palettes.peek(track),
      builder: (context, snapshot) =>
          _fill(s, snapshot.data?.wash(brightness) ?? s.glassTop),
    );
  }

  Widget _fill(SleeveColors s, Color fill) => AnimatedContainer(
    duration: const Duration(milliseconds: 400),
    clipBehavior: Clip.antiAlias,
    padding: padding,
    decoration: BoxDecoration(
      color: lifted ? Color.alphaBlend(s.hover, fill) : fill,
      borderRadius: borderRadius,
    ),
    child: child,
  );
}

/// A pill that goes back to a list: `‹ Albums`.
class BackPill extends StatelessWidget {
  final String label;
  final VoidCallback onBack;

  const BackPill({super.key, required this.label, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Semantics(
      button: true,
      label: 'Back to ${label.toLowerCase()}',
      excludeSemantics: true,
      child: Material(
        color: s.hover,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onBack,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left_rounded, size: 22, color: s.text),
                const SizedBox(width: 2),
                Text(
                  label,
                  style: sleeveBody(14, weight: FontWeight.w500, color: s.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A section's heading with an optional link to the full page on the right.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sleeveDisplay(22, weight: FontWeight.w700, color: s.text),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!))
          else
            const SizedBox(height: 40),
        ],
      ),
    );
  }
}

/// Mewsic's mark: an "m" with cat ears and two eyes, in Mewsic's orange.
class MewsicMark extends StatelessWidget {
  final double size;

  const MewsicMark({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Mewsic',
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(SleeveColors.of(context).mew),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  final Color color;

  _MarkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 32-unit grid and scaled to fit.
    canvas.scale(size.width / 32);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final outline = Path()
      ..moveTo(5, 27)
      ..lineTo(5, 9)
      ..lineTo(10, 4)
      ..lineTo(14, 10)
      ..lineTo(18, 10)
      ..lineTo(22, 4)
      ..lineTo(27, 9)
      ..lineTo(27, 27);
    canvas.drawPath(outline, stroke);
    final eye = Paint()..color = color;
    canvas.drawCircle(const Offset(12, 17), 1.8, eye);
    canvas.drawCircle(const Offset(20, 17), 1.8, eye);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

/// Shown while the first library scan is running.
class LoadingNote extends StatelessWidget {
  const LoadingNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Scanning your library…',
        style: sleeveBody(14, color: SleeveColors.of(context).dim),
      ),
    );
  }
}
