import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_theme.dart';
import 'lyrics_view.dart';
import 'player/queue_list.dart';
import 'player/transport_buttons.dart';
import 'sleeve_widgets.dart';

/// What the docked/slide-over right sidebar is showing.
enum SidePanelMode { queue, lyrics }

/// The right-hand sidebar for wide layouts. Purely shows either the queue
/// or the lyrics depending on which button the user toggled in the player
/// bar.
///
/// [docked] beside the page it has no fill of its own, like the sidebar on
/// the left, and takes the page's colours. Sliding over the page it needs
/// one to hide what is under it, so it takes the playing album's theme and
/// its deep colour.
class NowPlayingPanel extends StatelessWidget {
  final double width;
  final SidePanelMode mode;
  final VoidCallback onClose;
  final bool docked;

  const NowPlayingPanel({
    super.key,
    required this.width,
    required this.mode,
    required this.onClose,
    this.docked = false,
  });

  static const _padding = EdgeInsets.fromLTRB(18, 12, 18, 12);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;
    final tracks = player.queueInPlayOrder;
    final position = player.currentQueuePosition;
    final showLyrics = mode == SidePanelMode.lyrics;

    Widget content(BuildContext context) {
      final s = SleeveColors.of(context);
      // Material so the queue rows have something to paint their ink on,
      // and so text below takes the theme's colours.
      return Material(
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
      );
    }

    if (docked) {
      return SizedBox(
        width: width,
        child: Padding(
          padding: _padding,
          child: Builder(builder: content),
        ),
      );
    }
    return SizedBox(
      width: width,
      child: AlbumTheme(
        track: track,
        builder: (context, palette) => Panel(
          borderRadius: BorderRadius.circular(26),
          color: palette.background.withValues(alpha: 0.84),
          padding: _padding,
          child: content(context),
        ),
      ),
    );
  }
}
