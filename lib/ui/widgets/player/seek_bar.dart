import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/player/player_model.dart';
import '../../sleeve.dart';
import '../../theme.dart';

/// Draggable position line shared by every player surface. Dragging is
/// tracked locally so the line does not snap back to the stream's value
/// mid-gesture.
class SeekBar extends StatefulWidget {
  /// Puts the times either side of the line (the player bar) instead of
  /// underneath it (the phone sheet).
  final bool inline;

  /// Shows the time left, `-2:16`, in place of the total.
  final bool remaining;

  /// Played part and thumb; the theme's text colour unless given, as with
  /// the album accent on Now Playing.
  final Color? color;

  /// Colour of the times either side.
  final Color? timeColor;

  const SeekBar({
    super.key,
    this.inline = false,
    this.remaining = false,
    this.color,
    this.timeColor,
  });

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragValue;

  /// Held rather than read in [build], which runs on every drag step and
  /// would start the pacing over each time.
  late final Stream<Duration> _progress = context
      .read<PlayerModel>()
      .progressStream;

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final timeStyle = sleeveBody(
      12,
      color: widget.timeColor ?? s.dim,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final line = widget.color;
    final sliderTheme = line == null
        ? SliderTheme.of(context)
        : SliderTheme.of(context).copyWith(
            activeTrackColor: line,
            thumbColor: Colors.white,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
          );

    return StreamBuilder<Duration>(
      stream: _progress,
      builder: (context, positionSnap) {
        return StreamBuilder<Duration?>(
          stream: player.durationStream,
          builder: (context, durationSnap) {
            final duration =
                durationSnap.data ??
                player.currentTrack?.duration ??
                Duration.zero;
            final totalMs = duration.inMilliseconds.toDouble();
            final positionMs =
                positionSnap.data?.inMilliseconds.toDouble() ?? 0;
            final value = _dragValue ?? positionMs.clamp(0, totalMs);

            // A band of height to grab instead of just the 4px line.
            final slider = SizedBox(
              height: widget.inline ? 18 : 28,
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  min: 0,
                  max: totalMs > 0 ? totalMs : 1,
                  value: totalMs > 0 ? value.clamp(0, totalMs) : 0,
                  onChanged: totalMs > 0
                      ? (v) => setState(() => _dragValue = v)
                      : null,
                  onChangeEnd: (v) {
                    player.seek(Duration(milliseconds: v.round()));
                    setState(() => _dragValue = null);
                  },
                ),
              ),
            );

            final elapsed = Text(
              formatDuration(Duration(milliseconds: value.round())),
              style: timeStyle,
            );
            final end = Text(
              widget.remaining
                  ? '-${formatDuration(Duration(milliseconds: (totalMs - value).round()))}'
                  : formatDuration(duration),
              style: timeStyle,
            );

            if (widget.inline) {
              return Row(
                children: [
                  elapsed,
                  const SizedBox(width: 12),
                  Expanded(child: slider),
                  const SizedBox(width: 12),
                  end,
                ],
              );
            }
            return Column(
              children: [
                slider,
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [elapsed, end],
                ),
              ],
            );
          },
        );
      },
    );
  }
}
