import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'album_theme.dart';
import 'now_playing_sheet.dart';
import 'player/transport_buttons.dart';
import 'sleeve_widgets.dart';

/// Compact-layout player: a floating pill of glass tinted with the playing
/// album's colour, holding the song and pause/next, with a thin progress
/// line along its bottom edge. Tapping it opens [NowPlayingSheet] with the
/// full control set.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;

    return AlbumTheme(
      track: track,
      builder: (context, palette) {
        final s = SleeveColors.of(context);
        // With nothing playing on a light theme, the theme's own glass, as
        // on the tabs below; a white tint at album strength frosts it over.
        final plain =
            track == null && Theme.of(context).brightness == Brightness.light;
        return Glass(
          borderRadius: BorderRadius.circular(22),
          tint: plain ? null : palette.background.withValues(alpha: 0.78),
          rim: plain ? null : Colors.white.withValues(alpha: 0.2),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: track == null ? null : () => NowPlayingSheet.show(context),
              child: StreamBuilder<Duration>(
                stream: player.progressStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final total = track?.duration ?? Duration.zero;
                  final fraction = total.inMilliseconds > 0
                      ? position.inMilliseconds / total.inMilliseconds
                      : 0.0;

                  return Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
                        child: Row(
                          children: [
                            AlbumArt(size: 48, track: track, radius: 12),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                      track.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: sleeveBody(12, color: s.dim),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            PlayPauseButton(
                              fill: Colors.transparent,
                              onFill: s.text,
                            ),
                            SkipButton.next(size: 44, color: s.text),
                          ],
                        ),
                      ),
                      if (track != null)
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 3,
                          child: ProgressLine(
                            fraction: fraction,
                            height: 3,
                            color: palette.accent,
                            track: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
