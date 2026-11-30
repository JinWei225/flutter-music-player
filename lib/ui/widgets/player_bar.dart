import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'now_playing_panel.dart';
import 'now_playing_view.dart';
import 'player/seek_bar.dart';
import 'player/transport_buttons.dart';
import 'player/volume_control.dart';

/// Below this width the bar drops the volume control so the transport still
/// has room (a tablet held upright).
const double _kRoomyBarWidth = 1040;

/// The floating glass bar along the bottom of the window: the song on the
/// left (clicking it opens the full-window player), the transport and position
/// line in the middle, and volume, lyrics, queue and full-window buttons on
/// the right.
class PlayerBar extends StatelessWidget {
  /// Which side panel is open, or null when closed.
  final SidePanelMode? activePanel;
  final VoidCallback onToggleQueue;
  final VoidCallback onToggleLyrics;

  const PlayerBar({
    super.key,
    required this.activePanel,
    required this.onToggleQueue,
    required this.onToggleLyrics,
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
        onTap: track == null ? null : () => NowPlayingView.show(context),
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

    final lyricsOpen = activePanel == SidePanelMode.lyrics;
    final queueOpen = activePanel == SidePanelMode.queue;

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
                      const Flexible(child: VolumeControl(sliderWidth: 92)),
                      const SizedBox(width: 8),
                    ],
                    RoundIconButton(
                      tooltip: lyricsOpen ? 'Hide lyrics' : 'Show lyrics',
                      icon: Icons.lyrics_rounded,
                      iconSize: 20,
                      size: 40,
                      color: lyricsOpen ? s.mew : s.text,
                      background: lyricsOpen ? s.mewSoft : s.hover,
                      lit: lyricsOpen,
                      onPressed: onToggleLyrics,
                    ),
                    const SizedBox(width: 6),
                    RoundIconButton(
                      tooltip: queueOpen ? 'Hide queue' : 'Show queue',
                      icon: Icons.queue_music_rounded,
                      iconSize: 21,
                      size: 40,
                      color: queueOpen ? s.mew : s.text,
                      background: queueOpen ? s.mewSoft : s.hover,
                      lit: queueOpen,
                      onPressed: onToggleQueue,
                    ),
                    const SizedBox(width: 6),
                    RoundIconButton(
                      tooltip: 'Full-window player',
                      icon: Icons.open_in_full_rounded,
                      size: 40,
                      iconSize: 19,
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
