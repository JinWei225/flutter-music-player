import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/album.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../widgets/album_card.dart';
import '../widgets/phone_header.dart';
import '../widgets/sleeve_widgets.dart';
import 'all_songs_page.dart' show kPhoneDockClearance;

/// Widest a tile may grow before another column is added, and the spacing
/// between tiles.
const double _kMaxTileWidth = 220;
const double _kTileGap = 20;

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
                  mainAxisExtent:
                      tile - kAlbumCardPadding * 2 + kAlbumCardChrome,
                ),
                itemCount: albums.length,
                itemBuilder: (context, i) => AlbumCard(
                  album: albums[i],
                  tint: s.placeholderTints[i % s.placeholderTints.length],
                  playing:
                      current != null && albums[i].tracks.contains(current),
                  onTap: () => onOpenAlbum(albums[i]),
                  onPlay: () => context.read<PlayerModel>().playTracks(
                    albums[i].tracks,
                    shuffle: false,
                  ),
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
