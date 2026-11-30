import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/player/player_model.dart';
import '../album_palette.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'album_theme.dart';
import 'edit_track_info_dialog.dart';
import 'lyrics_view.dart';
import 'player/queue_list.dart';
import 'player/seek_bar.dart';
import 'player/transport_buttons.dart';
import 'player/volume_control.dart';
import 'track_row.dart' show showTrackMenu, TrackAction;

/// Full-screen player for compact layouts, where the bottom bar only has room
/// for a mini player. Painted in the playing album's colours, and carrying
/// every control the desktop player bar has: seek, transport, shuffle,
/// repeat, volume, the queue and the lyrics.
class NowPlayingSheet extends StatelessWidget {
  const NowPlayingSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const NowPlayingSheet(),
  );

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;
    final edit = track == null ? null : editTrackAction(context, track);

    return AlbumTheme(
      track: track,
      builder: (context, palette) {
        final s = SleeveColors.of(context);
        // Material rather than a decorated Container: the queue rows paint
        // their ink on the nearest Material ancestor.
        return Material(
          color: palette.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: double.infinity,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Row(
                    children: [
                      RoundIconButton(
                        tooltip: 'Close Now Playing',
                        icon: Icons.keyboard_arrow_down_rounded,
                        size: 44,
                        iconSize: 26,
                        color: s.text,
                        background: s.hover,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'PLAYING FROM ALBUM',
                              style: sleeveBody(
                                10,
                                weight: FontWeight.w600,
                                color: s.dim,
                              ).copyWith(letterSpacing: 0.8),
                            ),
                            if (track != null)
                              Text(
                                track.album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: sleeveBody(
                                  14,
                                  weight: FontWeight.w600,
                                  color: s.text,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (edit != null)
                        Builder(
                          builder: (context) => RoundIconButton(
                            tooltip: 'Track options',
                            icon: Icons.more_horiz_rounded,
                            size: 44,
                            iconSize: 24,
                            color: s.text,
                            background: s.hover,
                            onPressed: () async {
                              final box =
                                  context.findRenderObject() as RenderBox;
                              final choice = await showTrackMenu(
                                context,
                                box.localToGlobal(Offset(0, box.size.height)),
                                playNext: false,
                                edit: true,
                              );
                              if (choice == TrackAction.edit) edit();
                            },
                          ),
                        )
                      else
                        const SizedBox(width: 44),
                    ],
                  ),
                ),
                Expanded(
                  child: track == null
                      ? Center(
                          child: Text(
                            'Nothing playing',
                            style: sleeveBody(14, color: s.dim),
                          ),
                        )
                      : _Body(player: player, palette: palette),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  final PlayerModel player;
  final AlbumPalette palette;

  const _Body({required this.player, required this.palette});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final track = player.currentTrack!;
    final artSize = math.min(340.0, MediaQuery.sizeOf(context).width - 48);
    final queueLength = player.queueInPlayOrder.length;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: AlbumArt(size: artSize, track: track, radius: 24),
          ),
          const SizedBox(height: 20),
          Text(
            track.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: sleeveDisplay(28, color: s.text),
          ),
          const SizedBox(height: 2),
          Text(
            track.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sleeveBody(15, color: s.soft),
          ),
          const SizedBox(height: 12),
          SeekBar(remaining: true, color: palette.accent, timeColor: s.dim),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ShuffleButton(size: 48, color: s.soft, accent: palette.accent),
              SkipButton.previous(size: 56, color: s.text),
              PlayPauseButton(
                size: 72,
                fill: palette.accent,
                onFill: palette.onAccent,
              ),
              SkipButton.next(size: 56, color: s.text),
              RepeatButton(size: 48, color: s.soft, accent: palette.accent),
            ],
          ),
          const SizedBox(height: 12),
          VolumeControl(color: s.soft),
          const SizedBox(height: 18),
          UpNextTabs(
            trailing: '${player.currentQueuePosition + 1}/$queueLength',
            minHeight: 44,
          ),
          const SizedBox(height: 8),
          if (context.watch<LyricsToggle>().showLyrics)
            // A box of its own inside the scrolling sheet: tall enough to
            // read along, short enough that the controls stay a flick away.
            SizedBox(
              height: math.max(320.0, MediaQuery.sizeOf(context).height * 0.5),
              child: LyricsView(track: track),
            )
          else
            // Inside a scroll view already, so the list must size to its
            // content.
            const QueueList(
              shrinkWrap: true,
              horizontalPadding: 8,
              padding: EdgeInsets.zero,
              rowMinHeight: 52,
            ),
        ],
      ),
    );
  }
}
