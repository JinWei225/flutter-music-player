import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/player/player_model.dart';
import '../../sleeve.dart';

/// Speaker icon, slider and percentage. With [sliderWidth] it sizes to its
/// content (the player bar); without, the slider takes the free width (the
/// phone's Now Playing sheet).
class VolumeControl extends StatelessWidget {
  final double? sliderWidth;

  /// Track and icon colour; the theme's text colour unless given, as on an
  /// album-coloured Now Playing.
  final Color? color;

  const VolumeControl({super.key, this.sliderWidth, this.color});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final v = player.volume;
    final fg = color ?? s.dim;

    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: color ?? s.text,
        thumbColor: color ?? s.text,
        inactiveTrackColor: (color ?? s.text).withValues(alpha: 0.22),
      ),
      child: SizedBox(
        height: 24,
        child: Slider(
          min: 0,
          max: 1,
          value: v,
          onChanged: player.setVolume,
          semanticFormatterCallback: (v) => 'Volume ${(v * 100).round()}%',
        ),
      ),
    );

    return Row(
      mainAxisSize: sliderWidth == null ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Icon(
          v == 0
              ? Icons.volume_off_rounded
              : v < 0.5
              ? Icons.volume_down_rounded
              : Icons.volume_up_rounded,
          size: 20,
          color: fg,
        ),
        const SizedBox(width: 8),
        if (sliderWidth != null)
          SizedBox(width: sliderWidth, child: slider)
        else
          Expanded(child: slider),
        SizedBox(
          width: 44,
          child: Text(
            '${(v * 100).round()}%',
            textAlign: TextAlign.right,
            style: sleeveBody(
              12,
              color: fg,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }
}
