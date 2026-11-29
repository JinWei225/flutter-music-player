import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/album.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../theme.dart';
import 'album_art.dart';
import 'sleeve_widgets.dart';

/// A card's padding on each side of its cover.
const double kAlbumCardPadding = 10;

/// Height of everything in a card besides its square cover: the padding,
/// the gap, the three text lines underneath, and a little slack. Grids add
/// this to the cover's side to size their rows.
const double kAlbumCardChrome = kAlbumCardPadding * 2 + 12 + 22 + 19 * 2 + 4;

/// An album as a card: its cover, name, artist and length. Tapping opens it;
/// with [onPlay], hovering shows a round play button on the cover that
/// plays it straight away.
class AlbumCard extends StatefulWidget {
  final Album album;
  final Color tint;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  /// The artist under the name; false on an artist's own page, where the
  /// release year says more.
  final bool showArtist;

  const AlbumCard({
    super.key,
    required this.album,
    required this.tint,
    required this.playing,
    required this.onTap,
    this.onPlay,
    this.showArtist = true,
  });

  @override
  State<AlbumCard> createState() => _AlbumCardState();
}

class _AlbumCardState extends State<AlbumCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final album = widget.album;
    final count = album.tracks.length;
    final total = album.totalDuration;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(kAlbumCardPadding),
          decoration: BoxDecoration(
            color: widget.playing
                ? s.mewSoft
                : _hovered
                ? s.hover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => Stack(
                  children: [
                    AlbumArt(
                      size: constraints.maxWidth,
                      tint: widget.tint,
                      track: album.tracks.first,
                      radius: 16,
                    ),
                    if (widget.playing)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: s.mew,
                            shape: BoxShape.circle,
                          ),
                          child: PlayingBars(height: 12, color: s.onMew),
                        ),
                      )
                    else if (widget.onPlay != null && _hovered)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: _PlayButton(
                          label: 'Play ${album.name}',
                          onPressed: widget.onPlay!,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveBody(15, weight: FontWeight.w600, color: s.text),
              ),
              Text(
                widget.showArtist ? album.artist : (album.year ?? ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveBody(13, color: s.dim),
              ),
              Text(
                [
                  '$count ${count == 1 ? 'track' : 'tracks'}',
                  if (total > Duration.zero) formatDuration(total),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveBody(12, color: s.faint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round frosted play button that appears on a hovered cover.
class _PlayButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _PlayButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Tooltip(
      message: label,
      child: Material(
        color: s.mew,
        shape: const CircleBorder(),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(Icons.play_arrow_rounded, size: 26, color: s.onMew),
          ),
        ),
      ),
    );
  }
}

/// An [AlbumCard] wired to the player: lit while one of its songs plays,
/// playable from its hover button, and tinted by its place in a list when
/// it has no cover.
class PlayableAlbumCard extends StatelessWidget {
  final Album album;

  /// Its place in the list it sits in, which picks its placeholder tint.
  final int index;
  final ValueChanged<Album> onOpen;
  final bool showArtist;

  const PlayableAlbumCard({
    super.key,
    required this.album,
    required this.index,
    required this.onOpen,
    this.showArtist = true,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final current = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    return AlbumCard(
      album: album,
      tint: s.placeholderTints[index % s.placeholderTints.length],
      playing: current != null && album.tracks.contains(current),
      onTap: () => onOpen(album),
      showArtist: showArtist,
      onPlay: () =>
          context.read<PlayerModel>().playTracks(album.tracks, shuffle: false),
    );
  }
}

/// A strip of album cards that scrolls sideways, for a phone.
class AlbumStrip extends StatelessWidget {
  final List<Album> albums;
  final ValueChanged<Album> onOpen;
  final double cardWidth;
  final bool showArtist;

  const AlbumStrip({
    super.key,
    required this.albums,
    required this.onOpen,
    this.cardWidth = 160,
    this.showArtist = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: cardWidth - kAlbumCardPadding * 2 + kAlbumCardChrome,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: albums.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, i) => SizedBox(
          width: cardWidth,
          child: PlayableAlbumCard(
            album: albums[i],
            index: i,
            onOpen: onOpen,
            showArtist: showArtist,
          ),
        ),
      ),
    );
  }
}
