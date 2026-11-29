import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/album.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../theme.dart';
import '../widgets/album_art.dart';
import '../widgets/phone_header.dart';
import '../widgets/sleeve_widgets.dart';
import 'all_songs_page.dart' show kPhoneDockClearance;

/// Widest a tile may grow before another column is added, and the spacing
/// between tiles.
const double _kMaxTileWidth = 220;
const double _kTileGap = 20;

/// A tile's padding on each side of its cover.
const double _kTilePadding = 10;

/// Height of everything in a tile besides its square cover: the padding,
/// the gap, the three text lines underneath, and a little slack.
const double _kTileChrome = _kTilePadding * 2 + 12 + 20 + 18 * 2 + 6;

class AlbumsPage extends StatelessWidget {
  final ValueChanged<Album> onOpenAlbum;

  const AlbumsPage({super.key, required this.onOpenAlbum});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final library = context.watch<LibraryModel>();
    final current = context.watch<PlayerModel>().currentTrack;
    final albums = library.albums;
    final phone = isPhoneLayout(context);
    final subtitle = '${albums.length} albums · sorted by name';

    final grid = library.isLoading
        ? const LoadingNote()
        : albums.isEmpty
        ? Center(
            child: Text('No albums found', style: sleeveBody(14, color: s.dim)),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final inset = phone ? 32.0 : 0.0;
              final gap = phone ? 14.0 : _kTileGap;
              final width = constraints.maxWidth - inset;
              final columns = ((width + gap) / (_kMaxTileWidth + gap))
                  .ceil()
                  .clamp(phone ? 2 : 1, 99);
              final tile = (width - gap * (columns - 1)) / columns;
              return GridView.builder(
                padding: phone
                    ? const EdgeInsets.fromLTRB(16, 12, 16, kPhoneDockClearance)
                    : const EdgeInsets.only(bottom: 16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  // The cover is square at the tile's inner width; the text
                  // underneath is a fixed height.
                  mainAxisExtent: tile - _kTilePadding * 2 + _kTileChrome,
                ),
                itemCount: albums.length,
                itemBuilder: (context, i) => _AlbumTile(
                  album: albums[i],
                  tint: s.placeholderTints[i % s.placeholderTints.length],
                  playing:
                      current != null && albums[i].tracks.contains(current),
                  onTap: () => onOpenAlbum(albums[i]),
                ),
              );
            },
          );

    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneHeader(title: 'Albums', subtitle: subtitle),
          Expanded(child: grid),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(title: 'Albums', subtitle: subtitle),
        const SizedBox(height: 20),
        Expanded(child: grid),
      ],
    );
  }
}

class _AlbumTile extends StatefulWidget {
  final Album album;
  final Color tint;
  final bool playing;
  final VoidCallback onTap;

  const _AlbumTile({
    required this.album,
    required this.tint,
    required this.playing,
    required this.onTap,
  });

  @override
  State<_AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<_AlbumTile> {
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
          padding: const EdgeInsets.all(_kTilePadding),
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
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: s.mew,
                            shape: BoxShape.circle,
                          ),
                          child: PlayingBars(height: 12, color: s.onMew),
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
                album.artist,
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
