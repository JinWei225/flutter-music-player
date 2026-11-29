import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'now_playing_view.dart';
import 'player/seek_bar.dart';
import 'player/transport_buttons.dart';
import 'player/volume_control.dart';

/// Below this width the bar drops the volume control so the transport still
/// has room (a tablet held upright).
const double _kRoomyBarWidth = 860;

/// The floating glass bar along the bottom of the window: the song on the
/// left, the transport and position line in the middle, volume, the Now
/// Playing toggle and the full-window player on the right.
class PlayerBar extends StatelessWidget {
  final bool nowPlayingOpen;
  final VoidCallback onToggleNowPlaying;

  const PlayerBar({
    super.key,
    required this.nowPlayingOpen,
    required this.onToggleNowPlaying,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;

    final song = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: track == null ? null : onToggleNowPlaying,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AlbumArt(size: 52, track: track, radius: 12),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track?.title ?? 'Nothing playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sleeveBody(
                        14,
                        weight: FontWeight.w600,
                        color: track == null ? s.dim : s.text,
                      ),
                    ),
                    if (track != null)
                      Text(
                        track.album.isEmpty
                            ? track.artist
                            : '${track.artist} · ${track.album}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sleeveBody(12, color: s.dim),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Glass(
      borderRadius: BorderRadius.circular(26),
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final roomy = constraints.maxWidth >= _kRoomyBarWidth;
          return Row(
            children: [
              Expanded(
                flex: 3,
                child: Align(alignment: Alignment.centerLeft, child: song),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ShuffleButton(size: 36),
                        SizedBox(width: 4),
                        SkipButton.previous(),
                        SizedBox(width: 6),
                        PlayPauseButton(showShortcut: true),
                        SizedBox(width: 6),
                        SkipButton.next(),
                        SizedBox(width: 4),
                        RepeatButton(size: 36),
                      ],
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: const SeekBar(inline: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (roomy) ...[
                      const Flexible(child: VolumeControl(sliderWidth: 96)),
                      const SizedBox(width: 8),
                    ],
                    _NowPlayingToggle(
                      open: nowPlayingOpen,
                      onPressed: onToggleNowPlaying,
                    ),
                    const SizedBox(width: 6),
                    RoundIconButton(
                      tooltip: 'Full-window player',
                      icon: Icons.open_in_full_rounded,
                      size: 44,
                      iconSize: 20,
                      color: track == null ? s.faint : s.text,
                      background: s.hover,
                      onPressed: track == null
                          ? null
                          : () => NowPlayingView.show(context),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Opens and closes Now Playing (cover, lyrics and the queue).
class _NowPlayingToggle extends StatelessWidget {
  final bool open;
  final VoidCallback onPressed;

  const _NowPlayingToggle({required this.open, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return RoundIconButton(
      tooltip: open ? 'Hide Now Playing' : 'Show Now Playing',
      icon: Icons.queue_music_rounded,
      iconSize: 22,
      size: 44,
      color: open ? s.mew : s.text,
      background: open ? s.mewSoft : s.hover,
      onPressed: onPressed,
    );
  }
}
