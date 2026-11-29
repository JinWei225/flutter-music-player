import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/library/recent_albums.dart';
import '../../core/models/album.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../widgets/album_card.dart';
import '../widgets/edit_track_info_dialog.dart';
import '../widgets/phone_header.dart';
import '../widgets/play_next.dart';
import '../widgets/sleeve_widgets.dart';
import '../widgets/track_row.dart';
import 'all_songs_page.dart' show LibraryEmptyState, kPhoneDockClearance;

/// Songs shown on Home before "See all".
const int _kSongPreview = 6;

/// Widest an album card in the row may grow before another fits.
const double _kMaxCardWidth = 210;
const double _kCardGap = 20;

/// The landing page: a greeting with the library's totals and a way to
/// start it all, the albums played most recently, and the first few songs.
class HomePage extends StatelessWidget {
  final ValueChanged<Album> onOpenAlbum;
  final VoidCallback onShowAlbums;
  final VoidCallback onShowSongs;

  const HomePage({
    super.key,
    required this.onOpenAlbum,
    required this.onShowAlbums,
    required this.onShowSongs,
  });

  /// Good morning, afternoon or evening, by the clock.
  static String greeting(DateTime now) => switch (now.hour) {
    >= 5 && < 12 => 'Good morning',
    >= 12 && < 18 => 'Good afternoon',
    _ => 'Good evening',
  };

  /// "4 hr 12 min", "38 min".
  static String libraryLength(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h hr' : '$h hr $m min';
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryModel>();
    final phone = isPhoneLayout(context);

    if (library.isLoading) return const LoadingNote();
    final tracks = library.sortedTracks;
    if (tracks.isEmpty) {
      return LibraryEmptyState(
        source: library.source.description,
        error: library.error,
      );
    }

    final recent = context.watch<RecentAlbums>().resolve(library.albums);
    // Before anything has been played there is nothing to jump back into,
    // so the row offers the library's own albums instead.
    final shelf = recent.isEmpty ? library.albums : recent;
    final shelfTitle = recent.isEmpty ? 'Your albums' : 'Jump back in';
    final total = tracks.fold(
      Duration.zero,
      (sum, t) => sum + (t.duration ?? Duration.zero),
    );
    final counts =
        '${library.trackCount} songs · ${library.albums.length} albums';
    final title = greeting(DateTime.now());

    final sections = [
      _SectionHeader(
        title: shelfTitle,
        action: 'All albums',
        onAction: onShowAlbums,
      ),
      const SizedBox(height: 10),
      if (phone)
        _AlbumStrip(albums: shelf, onOpenAlbum: onOpenAlbum)
      else
        _AlbumRow(albums: shelf, onOpenAlbum: onOpenAlbum),
      SizedBox(height: phone ? 20 : 28),
    ];

    final songs = _SongPreview(
      tracks: tracks,
      onShowSongs: onShowSongs,
      phone: phone,
    );

    if (phone) {
      return ListView(
        padding: const EdgeInsets.only(bottom: kPhoneDockClearance),
        children: [
          PhoneHeader(title: title, subtitle: counts),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: _StartButtons(tracks: tracks, fillWidth: true),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...sections, songs],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final heading = PageTitle(
              title: title,
              subtitle: '$counts · ${libraryLength(total)} in your library',
            );
            final start = _StartButtons(tracks: tracks);
            if (box.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 14), start],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: heading),
                const SizedBox(width: 16),
                start,
              ],
            );
          },
        ),
        const SizedBox(height: 32),
        ...sections,
        songs,
      ],
    );
  }
}

/// Shuffle everything, and Play all in order.
class _StartButtons extends StatelessWidget {
  final List<Track> tracks;

  /// When true the pair splits the row evenly, for the phone layout.
  final bool fillWidth;

  const _StartButtons({required this.tracks, this.fillWidth = false});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerModel>();
    final shuffle = PillButton(
      primary: true,
      icon: Icons.shuffle_rounded,
      label: fillWidth ? 'Shuffle' : 'Shuffle everything',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () => player.playTracks(tracks, shuffle: true),
    );
    final play = PillButton(
      icon: Icons.play_arrow_rounded,
      label: 'Play all',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () => player.playTracks(tracks, shuffle: false),
    );
    if (!fillWidth) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [shuffle, const SizedBox(width: 10), play],
      );
    }
    return Row(
      children: [
        Expanded(child: shuffle),
        const SizedBox(width: 12),
        Expanded(child: play),
      ],
    );
  }
}

/// A section's heading with a link to the full page on the right.
class _SectionHeader extends StatelessWidget {
  final String title;
  final String action;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sleeveDisplay(22, weight: FontWeight.w700, color: s.text),
            ),
          ),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}

/// One row of album cards, as many as fit the width (the desktop shelf).
class _AlbumRow extends StatelessWidget {
  final List<Album> albums;
  final ValueChanged<Album> onOpenAlbum;

  const _AlbumRow({required this.albums, required this.onOpenAlbum});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            ((box.maxWidth + _kCardGap) / (_kMaxCardWidth + _kCardGap))
                .ceil()
                .clamp(2, 99);
        final card = (box.maxWidth - _kCardGap * (columns - 1)) / columns;
        final shown = albums.take(columns).toList();
        return SizedBox(
          height: card - kAlbumCardPadding * 2 + kAlbumCardChrome,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) const SizedBox(width: _kCardGap),
                Expanded(
                  child: i < shown.length
                      ? _ShelfCard(
                          album: shown[i],
                          index: i,
                          onOpenAlbum: onOpenAlbum,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// The phone's shelf: a strip of cards that scrolls sideways.
class _AlbumStrip extends StatelessWidget {
  final List<Album> albums;
  final ValueChanged<Album> onOpenAlbum;

  const _AlbumStrip({required this.albums, required this.onOpenAlbum});

  static const double _cardWidth = 160;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _cardWidth - kAlbumCardPadding * 2 + kAlbumCardChrome,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: albums.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, i) => SizedBox(
          width: _cardWidth,
          child: _ShelfCard(
            album: albums[i],
            index: i,
            onOpenAlbum: onOpenAlbum,
          ),
        ),
      ),
    );
  }
}

class _ShelfCard extends StatelessWidget {
  final Album album;
  final int index;
  final ValueChanged<Album> onOpenAlbum;

  const _ShelfCard({
    required this.album,
    required this.index,
    required this.onOpenAlbum,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final current = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    return AlbumCard(
      album: album,
      tint: s.placeholderTints[index % s.placeholderTints.length],
      playing: current != null && album.tracks.contains(current),
      onTap: () => onOpenAlbum(album),
      onPlay: () =>
          context.read<PlayerModel>().playTracks(album.tracks, shuffle: false),
    );
  }
}

/// The first few songs in the library's current order, in a glass card,
/// with a link to all of them.
class _SongPreview extends StatelessWidget {
  final List<Track> tracks;
  final VoidCallback onShowSongs;
  final bool phone;

  const _SongPreview({
    required this.tracks,
    required this.onShowSongs,
    required this.phone,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerModel>();
    final current = context.select<PlayerModel, Track?>((p) => p.currentTrack);
    final shown = tracks.take(_kSongPreview).toList();

    final rows = Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++)
            TrackRow(
              leading: '${i + 1}',
              title: shown[i].title,
              artist: shown[i].artist,
              album: shown[i].album,
              duration: shown[i].duration,
              isCurrent: current == shown[i],
              art: shown[i],
              // The whole library plays, in its current order, from here.
              onPlay: () => player.playTracks(tracks, startIndex: i),
              onPlayNext: playNextAction(context, shown[i]),
              onEdit: editTrackAction(context, shown[i]),
            ),
        ],
      ),
    );
    final header = _SectionHeader(
      title: 'Songs',
      action: 'See all ${tracks.length}',
      onAction: onShowSongs,
    );

    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const SizedBox(height: 4), rows],
      );
    }
    return Glass(
      borderRadius: BorderRadius.circular(26),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const SizedBox(height: 4), rows],
      ),
    );
  }
}
