import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../../../core/player/player_model.dart';
import '../../sleeve.dart';

/// The round play/pause button. Filled with the text colour in the library
/// chrome; Now Playing passes the album's accent as [fill] and the matching
/// [onFill] for the glyph.
class PlayPauseButton extends StatelessWidget {
  final double size;
  final Color? fill;
  final Color? onFill;

  /// Mentions the Space shortcut in the tooltip; only true where a keyboard
  /// is likely.
  final bool showShortcut;

  const PlayPauseButton({
    super.key,
    this.size = 44,
    this.fill,
    this.onFill,
    this.showShortcut = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final enabled = player.hasTrack;
    final verb = player.isPlaying ? 'Pause' : 'Play';
    final bg = enabled ? (fill ?? s.text) : s.raised;
    final fg = enabled ? (onFill ?? s.ink) : s.faint;

    return Tooltip(
      message: showShortcut ? '$verb (Space)' : verb,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? player.togglePlayPause : null,
          hoverColor: fg.withValues(alpha: 0.08),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: size * 0.5,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Previous / next track.
class SkipButton extends StatelessWidget {
  final bool forward;
  final double size;
  final Color? color;

  const SkipButton.previous({super.key, this.size = 40, this.color})
    : forward = false;

  const SkipButton.next({super.key, this.size = 40, this.color})
    : forward = true;

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final enabled = player.hasTrack;
    return RoundIconButton(
      tooltip: forward ? 'Next' : 'Previous',
      icon: forward ? Icons.skip_next_rounded : Icons.skip_previous_rounded,
      size: size,
      iconSize: size * 0.62,
      color: enabled ? (color ?? s.text) : s.faint,
      onPressed: enabled ? (forward ? player.next : player.previous) : null,
    );
  }
}

/// Toggles shuffle; lit in [accent] while it is on.
class ShuffleButton extends StatelessWidget {
  final double size;
  final Color? color;
  final Color? accent;

  const ShuffleButton({super.key, this.size = 40, this.color, this.accent});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    return RoundIconButton(
      tooltip: player.shuffle ? 'Shuffle: on' : 'Shuffle: off',
      icon: Icons.shuffle_rounded,
      size: size,
      iconSize: size * 0.48,
      color: player.shuffle ? (accent ?? s.mew) : (color ?? s.dim),
      onPressed: player.toggleShuffle,
      lit: player.shuffle,
    );
  }
}

/// Cycles repeat off → list → one; lit in [accent] unless off.
class RepeatButton extends StatelessWidget {
  final double size;
  final Color? color;
  final Color? accent;

  const RepeatButton({super.key, this.size = 40, this.color, this.accent});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final (icon, tooltip) = switch (player.repeat) {
      RepeatMode.off => (Icons.repeat_rounded, 'Repeat: off'),
      RepeatMode.all => (Icons.repeat_rounded, 'Repeat: list'),
      RepeatMode.one => (Icons.repeat_one_rounded, 'Repeat: one'),
    };
    final on = player.repeat != RepeatMode.off;
    return RoundIconButton(
      tooltip: tooltip,
      icon: icon,
      size: size,
      iconSize: size * 0.48,
      color: on ? (accent ?? s.mew) : (color ?? s.dim),
      onPressed: player.cycleRepeat,
      lit: on,
    );
  }
}

/// A round, borderless icon button with a tooltip. [lit] adds a small dot
/// under the icon, so an on state does not rely on colour alone.
class RoundIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? background;
  final bool lit;

  const RoundIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.size = 40,
    this.iconSize = 20,
    this.color,
    this.background,
    this.lit = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final fg = color ?? s.dim;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          hoverColor: s.hover,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: iconSize, color: fg),
                if (lit)
                  Positioned(
                    bottom: size * 0.12,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: fg,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
