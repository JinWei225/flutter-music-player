import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/artist.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../widgets/album_art.dart';
import '../widgets/phone_header.dart';
import '../widgets/sleeve_widgets.dart';
import 'all_songs_page.dart' show phoneDockClearance;

/// Widest an artist card may grow before another column is added.
const double _kMaxCardWidth = 220;
const double _kCardGap = 20;

/// Height of an artist card: its padding, the round cover, and two lines.
const double _kCardHeight = 22 + 148 + 14 + 28 + 19 + 18;

/// "1 album · 3 songs".
String artistCounts(Artist a) {
  final albums = a.albums.length;
  final songs = a.songCount;
  return '${albums == 1 ? '1 album' : '$albums albums'} · '
      '${songs == 1 ? '1 song' : '$songs songs'}';
}

/// Every artist, by name: glass cards on desktop, a list on a phone.
class ArtistsPage extends StatelessWidget {
  final ValueChanged<Artist> onOpenArtist;

  const ArtistsPage({super.key, required this.onOpenArtist});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final library = context.watch<LibraryModel>();
    final artists = library.artists;
    final phone = isPhoneLayout(context);
    final subtitle =
        '${artists.length} ${artists.length == 1 ? 'artist' : 'artists'}'
        ' · sorted by name';

    final Widget body;
    if (library.isLoading) {
      body = const LoadingNote();
    } else if (artists.isEmpty) {
      body = Center(
        child: Text('No artists found', style: sleeveBody(14, color: s.dim)),
      );
    } else if (phone) {
      body = ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, phoneDockClearance(context)),
        children: [
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final a in artists)
                  _ArtistRow(artist: a, onTap: () => onOpenArtist(a)),
              ],
            ),
          ),
        ],
      );
    } else {
      body = LayoutBuilder(
        builder: (context, box) {
          final columns =
              ((box.maxWidth + _kCardGap) / (_kMaxCardWidth + _kCardGap))
                  .ceil()
                  .clamp(1, 99);
          return GridView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: _kCardGap,
              crossAxisSpacing: _kCardGap,
              mainAxisExtent: _kCardHeight,
            ),
            itemCount: artists.length,
            itemBuilder: (context, i) => _ArtistCard(
              artist: artists[i],
              onTap: () => onOpenArtist(artists[i]),
            ),
          );
        },
      );
    }

    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneHeader(title: 'Artists', subtitle: subtitle),
          Expanded(child: body),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(title: 'Artists', subtitle: subtitle),
        const SizedBox(height: 20),
        Expanded(child: body),
      ],
    );
  }
}

class _ArtistCard extends StatefulWidget {
  final Artist artist;
  final VoidCallback onTap;

  const _ArtistCard({required this.artist, required this.onTap});

  @override
  State<_ArtistCard> createState() => _ArtistCardState();
}

class _ArtistCardState extends State<_ArtistCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final artist = widget.artist;
    final current = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    final playing = current != null && artist.tracks.contains(current);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        // Bare on the page like an album card; the playing artist keeps
        // the orange highlight, and a hovered card takes a faint one.
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 14),
          decoration: BoxDecoration(
            color: playing
                ? s.mewSoft
                : (_hovered ? s.hover : s.hover.withValues(alpha: 0)),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            children: [
              Stack(
                children: [
                  AlbumArt(
                    size: 148,
                    track: artist.albums.first.tracks.first,
                    circle: true,
                  ),
                  if (playing)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: s.mew,
                          shape: BoxShape.circle,
                        ),
                        child: PlayingBars(height: 12, color: s.onMew),
                      ),
                    )
                  else if (_hovered)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Tooltip(
                        message: 'Play ${artist.name}',
                        child: Material(
                          color: s.mew,
                          shape: const CircleBorder(),
                          elevation: 6,
                          shadowColor: Colors.black.withValues(alpha: 0.4),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => context.read<PlayerModel>().playTracks(
                              artist.tracks,
                              shuffle: false,
                            ),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 26,
                                color: s.onMew,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: sleeveDisplay(
                  19,
                  weight: FontWeight.w700,
                  color: s.text,
                ),
              ),
              Text(
                artistCounts(artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveBody(13, color: s.dim),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistRow extends StatelessWidget {
  final Artist artist;
  final VoidCallback onTap;

  const _ArtistRow({required this.artist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            AlbumArt(
              size: 56,
              track: artist.albums.first.tracks.first,
              circle: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sleeveDisplay(
                      18,
                      weight: FontWeight.w700,
                      color: s.text,
                    ),
                  ),
                  Text(
                    artistCounts(artist),
                    style: sleeveBody(13, color: s.dim),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: s.faint),
          ],
        ),
      ),
    );
  }
}
