import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/album.dart';
import '../../core/models/artist.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../theme.dart';
import '../widgets/album_art.dart';
import '../widgets/album_card.dart';
import '../widgets/edit_track_info_dialog.dart';
import '../widgets/library_navigation.dart';
import '../widgets/phone_header.dart';
import '../widgets/play_next.dart';
import '../widgets/sleeve_widgets.dart';
import '../widgets/track_row.dart';
import 'all_songs_page.dart' show phoneDockClearance;
import 'artists_page.dart' show artistCounts;

/// Widest an album card may grow before another column is added.
const double _kMaxCardWidth = 210;
const double _kCardGap = 20;

/// One artist: their round cover and names over their albums and songs.
class ArtistDetailPage extends StatelessWidget {
  final Artist artist;
  final VoidCallback onBack;
  final ValueChanged<Album> onOpenAlbum;

  const ArtistDetailPage({
    super.key,
    required this.artist,
    required this.onBack,
    required this.onOpenAlbum,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final phone = isPhoneLayout(context);
    final player = context.read<PlayerModel>();
    final current = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    final tracks = artist.tracks;
    final cover = artist.albums.first.tracks.first;
    final details = [
      artistCounts(artist),
      if (artist.totalDuration > Duration.zero)
        formatDuration(artist.totalDuration),
    ].join(' · ');

    final actions = _Actions(tracks: tracks, fillWidth: phone);

    final songs = Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          for (var i = 0; i < tracks.length; i++)
            TrackRow(
              leading: '${i + 1}',
              title: tracks[i].title,
              // Guests are credited on the row; the page is the album
              // artist's.
              artist: tracks[i].artist == artist.name ? null : tracks[i].artist,
              album: tracks[i].album,
              duration: tracks[i].duration,
              isCurrent: current == tracks[i],
              art: tracks[i],
              onPlay: () => player.playTracks(tracks, startIndex: i),
              onPlayNext: playNextAction(context, tracks[i]),
              onAddToQueue: addToQueueAction(context, tracks[i]),
              onEdit: editTrackAction(context, tracks[i]),
              onReveal: revealAction(context, tracks[i]),
            ),
        ],
      ),
    );

    if (phone) {
      return ListView(
        padding: EdgeInsets.only(bottom: phoneDockClearance(context)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: BackPill(label: 'Artists', onBack: onBack),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              children: [
                AlbumArt(size: 180, track: cover, circle: true),
                const SizedBox(height: 16),
                Text(
                  artist.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: sleeveDisplay(28, color: s.text),
                ),
                const SizedBox(height: 4),
                Text(details, style: sleeveBody(13, color: s.dim)),
                const SizedBox(height: 16),
                actions,
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Albums'),
                AlbumStrip(
                  albums: artist.albums,
                  onOpen: onOpenAlbum,
                  showArtist: false,
                ),
                const SizedBox(height: 16),
                const SectionHeader(title: 'Songs'),
                songs,
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: BackPill(label: 'Artists', onBack: onBack),
        ),
        const SizedBox(height: 14),
        Glass(
          borderRadius: BorderRadius.circular(30),
          padding: const EdgeInsets.all(22),
          child: Row(
            children: [
              AlbumArt(size: 176, track: cover, circle: true),
              const SizedBox(width: 28),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ARTIST', style: sectionLabelStyle(context)),
                    const SizedBox(height: 8),
                    Text(
                      artist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: sleeveDisplay(44, color: s.text),
                    ),
                    const SizedBox(height: 6),
                    Text(details, style: sleeveBody(14, color: s.dim)),
                    const SizedBox(height: 18),
                    actions,
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const SectionHeader(title: 'Albums'),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final columns =
                ((box.maxWidth + _kCardGap) / (_kMaxCardWidth + _kCardGap))
                    .ceil()
                    .clamp(2, 99);
            final card = (box.maxWidth - _kCardGap * (columns - 1)) / columns;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: _kCardGap,
                crossAxisSpacing: _kCardGap,
                mainAxisExtent: card - kAlbumCardPadding * 2 + kAlbumCardChrome,
              ),
              itemCount: artist.albums.length,
              itemBuilder: (context, i) => PlayableAlbumCard(
                album: artist.albums[i],
                index: i,
                onOpen: onOpenAlbum,
                showArtist: false,
              ),
            );
          },
        ),
        const SizedBox(height: 26),
        Glass(
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(title: 'Songs'),
              const SizedBox(height: 4),
              songs,
            ],
          ),
        ),
      ],
    );
  }
}

/// Play all and Shuffle for everything by the artist.
class _Actions extends StatelessWidget {
  final List<Track> tracks;
  final bool fillWidth;

  const _Actions({required this.tracks, this.fillWidth = false});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerModel>();
    final play = PillButton(
      primary: true,
      icon: Icons.play_arrow_rounded,
      label: 'Play all',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () => player.playTracks(tracks, shuffle: false),
    );
    final shuffle = PillButton(
      icon: Icons.shuffle_rounded,
      label: 'Shuffle',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () => player.playTracks(tracks, shuffle: true),
    );
    if (!fillWidth) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [play, const SizedBox(width: 10), shuffle],
      );
    }
    return Row(
      children: [
        Expanded(child: play),
        const SizedBox(width: 12),
        Expanded(child: shuffle),
      ],
    );
  }
}
