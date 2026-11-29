import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'album_theme.dart';
import 'lyrics_view.dart';
import 'now_playing_view.dart';
import 'player/queue_list.dart';
import 'player/transport_buttons.dart';

/// Now Playing for wide layouts: a glass panel tinted with the playing
/// album's colours, the cover and names on top, then the lyrics or the
/// queue. Docked beside the library on desktop; slid over it on a tablet
/// held upright. Transport lives in the player bar, which is always visible
/// alongside, so it is not repeated here.
class NowPlayingPanel extends StatelessWidget {
  final double width;
  final VoidCallback onClose;

  const NowPlayingPanel({
    super.key,
    required this.width,
    required this.onClose,
  });

  static const _padding = EdgeInsets.fromLTRB(18, 12, 18, 12);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;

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
                        child: Text(
                          'Now playing',
                          style: sleeveBody(
                            13,
                            weight: FontWeight.w600,
                            color: s.dim,
                          ),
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
                        tooltip: 'Hide Now Playing',
                        icon: Icons.close_rounded,
                        size: 36,
                        color: s.text,
                        background: s.hover,
                        onPressed: onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: track == null
                        ? Center(
                            child: Text(
                              'Nothing playing',
                              style: sleeveBody(14, color: s.dim),
                            ),
                          )
                        : _Contents(
                            track: track,
                            artSize: width - _padding.horizontal,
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

class _Contents extends StatelessWidget {
  final Track track;
  final double artSize;

  const _Contents({required this.track, required this.artSize});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final tracks = player.queueInPlayOrder;
    final position = player.currentQueuePosition;
    final tabs = Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: UpNextTabs(trailing: '${position + 1}/${tracks.length}'),
    );
    final hero = _Hero(track: track, artSize: artSize);

    if (context.watch<LyricsToggle>().showLyrics) {
      return _WithLyrics(
        hero: hero,
        heroHeight: artSize,
        tabs: tabs,
        lyrics: LyricsView(track: track),
      );
    }
    // One list so the art scrolls away under a long queue rather than
    // pinning the queue into a short strip.
    return ListView.builder(
      itemCount: tracks.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) return hero;
        if (i == 1) return tabs;
        final index = i - 2;
        final t = tracks[index];
        return QueueRow(
          index: index,
          title: t.title,
          artist: t.artist,
          duration: t.duration,
          isCurrent: index == position,
          isPast: index < position,
          horizontalPadding: 8,
          onTap: () => player.playQueuePosition(index),
          onPlayNext: index == position ? null : () => player.playNext(t),
        );
      },
    );
  }
}

/// The cover and names with the lyrics below. The lyrics take whatever
/// height is left, so the line being sung stays in view without the panel
/// itself scrolling. In a window too short for that, everything scrolls as
/// one list again and the lyrics get a box of their own height.
class _WithLyrics extends StatelessWidget {
  final Widget hero;
  final Widget tabs;
  final Widget lyrics;

  /// The cover's side; the names and tabs below it add [_belowArt] at most.
  final double heroHeight;

  const _WithLyrics({
    required this.hero,
    required this.heroHeight,
    required this.tabs,
    required this.lyrics,
  });

  /// Names (a two-line title at most) plus the tabs.
  static const _belowArt = 160.0;
  static const _minLyrics = 200.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxHeight - heroHeight - _belowArt >= _minLyrics) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              hero,
              tabs,
              Expanded(child: lyrics),
            ],
          );
        }
        return ListView(
          children: [
            hero,
            tabs,
            SizedBox(height: 300, child: lyrics),
          ],
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  final Track track;
  final double artSize;

  const _Hero({required this.track, required this.artSize});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AlbumArt(size: artSize, track: track, radius: 20),
        const SizedBox(height: 16),
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: sleeveDisplay(24, color: s.text),
        ),
        const SizedBox(height: 4),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sleeveBody(15, weight: FontWeight.w500, color: s.soft),
        ),
        Text(
          track.album,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sleeveBody(13, color: s.dim),
        ),
      ],
    );
  }
}
