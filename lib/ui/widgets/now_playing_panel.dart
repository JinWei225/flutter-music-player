import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_theme.dart';
import 'lyrics_view.dart';
import 'now_playing_view.dart';
import 'player/queue_list.dart';
import 'player/transport_buttons.dart';

/// What the docked/slide-over right sidebar is showing.
enum SidePanelMode { queue, lyrics }

/// Right-hand glass panel for wide layouts, tinted with the playing album's
/// colours. Purely shows either the queue or the lyrics depending on which
/// button the user toggled in the player bar.
class NowPlayingPanel extends StatelessWidget {
  final double width;
  final SidePanelMode mode;
  final VoidCallback onClose;

  const NowPlayingPanel({
    super.key,
    required this.width,
    required this.mode,
    required this.onClose,
  });

  static const _padding = EdgeInsets.fromLTRB(18, 12, 18, 12);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;
    final tracks = player.queueInPlayOrder;
    final position = player.currentQueuePosition;
    final showLyrics = mode == SidePanelMode.lyrics;

    return SizedBox(
      width: width,
      child: AlbumTheme(
        track: track,
        builder: (context, palette) {
          final s = SleeveColors.of(context);
          return Glass(
            borderRadius: BorderRadius.circular(26),
            tint: palette.background.withValues(alpha: 0.84),
            rim: Colors.white.withValues(alpha: 0.18),
            padding: _padding,
            // Material so the queue rows have something to paint their ink
            // on, and so text below takes the album theme's colours.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Text(
                              showLyrics ? 'Lyrics' : 'Queue',
                              style: sleeveDisplay(
                                18,
                                weight: FontWeight.w700,
                                color: s.text,
                              ),
                            ),
                            if (!showLyrics &&
                                track != null &&
                                tracks.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${position + 1}/${tracks.length}',
                                style: sleeveBody(12, color: s.dim),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (track != null) ...[
                        RoundIconButton(
                          tooltip: 'Full-window player',
                          icon: Icons.open_in_full_rounded,
                          size: 36,
                          iconSize: 18,
                          color: s.text,
                          background: s.hover,
                          onPressed: () => NowPlayingView.show(context),
                        ),
                        const SizedBox(width: 6),
                      ],
                      RoundIconButton(
                        tooltip: showLyrics ? 'Hide lyrics' : 'Hide queue',
                        icon: Icons.close_rounded,
                        size: 36,
                        color: s.text,
                        background: s.hover,
                        onPressed: onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: track == null
                        ? Center(
                            child: Text(
                              'Nothing playing',
                              style: sleeveBody(14, color: s.dim),
                            ),
                          )
                        : showLyrics
                        ? LyricsView(track: track)
                        : const QueueList(
                            horizontalPadding: 8,
                            padding: EdgeInsets.only(bottom: 8),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
