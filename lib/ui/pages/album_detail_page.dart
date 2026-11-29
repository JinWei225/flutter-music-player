import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/album.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../theme.dart';
import '../widgets/album_art.dart';
import '../widgets/edit_track_info_dialog.dart';
import '../widgets/phone_header.dart';
import '../widgets/play_next.dart';
import '../widgets/sleeve_widgets.dart';
import '../widgets/track_row.dart';
import 'all_songs_page.dart' show kPhoneDockClearance;

/// One album: a glass header with its cover, names and play buttons over
/// the track list.
class AlbumDetailPage extends StatelessWidget {
  final Album album;
  final VoidCallback onBack;

  const AlbumDetailPage({super.key, required this.album, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final current = player.currentTrack;
    final phone = isPhoneLayout(context);
    // Only a compilation needs an artist per row; on a one-artist album it
    // would repeat the header on every line.
    final mixedArtists = album.tracks.map((t) => t.artist).toSet().length > 1;

    Widget row(int i) {
      final t = album.tracks[i];
      return TrackRow(
        // Show the album's own track numbering, not the row position.
        leading: '${t.trackNumber ?? i + 1}',
        title: t.title,
        artist: mixedArtists ? t.artist : null,
        duration: t.duration,
        isCurrent: current == t,
        onPlay: () => player.playTracks(album.tracks, startIndex: i),
        onPlayNext: playNextAction(context, t),
        onEdit: editTrackAction(context, t),
      );
    }

    if (phone) {
      // One scrolling column: the header scrolls away under a long album.
      return ListView(
        padding: const EdgeInsets.only(bottom: kPhoneDockClearance),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _BackButton(onBack: onBack),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              children: [
                AlbumArt(size: 220, track: album.tracks.first, radius: 22),
                const SizedBox(height: 16),
                _Info(album: album, compact: true),
                const SizedBox(height: 16),
                _Actions(album: album, fillWidth: true),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (var i = 0; i < album.tracks.length; i++) row(i),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: _BackButton(onBack: onBack),
        ),
        const SizedBox(height: 14),
        Glass(
          borderRadius: BorderRadius.circular(30),
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // A narrow page (Now Playing docked on a small window) gets a
              // smaller cover rather than a squeezed title.
              final artSize = constraints.maxWidth < 560 ? 140.0 : 200.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AlbumArt(
                    size: artSize,
                    track: album.tracks.first,
                    radius: 20,
                  ),
                  const SizedBox(width: 28),
                  Expanded(
                    child: _Info(
                      album: album,
                      compact: false,
                      actions: _Actions(album: album),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Glass(
            borderRadius: BorderRadius.circular(26),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TrackListHeader(showArtist: mixedArtists, showAlbum: false),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      itemCount: album.tracks.length,
                      itemBuilder: (context, i) => row(i),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Back to the albums grid.
class _BackButton extends StatelessWidget {
  final VoidCallback onBack;

  const _BackButton({required this.onBack});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Semantics(
      button: true,
      label: 'Back to albums',
      excludeSemantics: true,
      child: Material(
        color: s.hover,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onBack,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left_rounded, size: 22, color: s.text),
                const SizedBox(width: 2),
                Text(
                  'Albums',
                  style: sleeveBody(14, weight: FontWeight.w500, color: s.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Play all and Shuffle for the album.
class _Actions extends StatelessWidget {
  final Album album;

  /// When true the buttons split the row evenly, for the phone layout.
  final bool fillWidth;

  const _Actions({required this.album, this.fillWidth = false});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerModel>();

    final play = PillButton(
      primary: true,
      icon: Icons.play_arrow_rounded,
      label: 'Play all',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () =>
          player.playTracks(album.tracks, startIndex: 0, shuffle: false),
    );
    final shuffle = PillButton(
      icon: Icons.shuffle_rounded,
      label: 'Shuffle',
      minHeight: fillWidth ? 48 : 44,
      onPressed: () => player.playTracks(album.tracks, shuffle: true),
    );

    if (!fillWidth) {
      return Row(
        children: [
          Flexible(child: play),
          const SizedBox(width: 10),
          Flexible(child: shuffle),
        ],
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

class _Info extends StatelessWidget {
  final Album album;

  /// The phone's centred, smaller version, without the ALBUM label.
  final bool compact;
  final Widget? actions;

  const _Info({required this.album, required this.compact, this.actions});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final align = compact ? TextAlign.center : TextAlign.start;

    return Column(
      crossAxisAlignment: compact
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) ...[
          Text('ALBUM', style: sectionLabelStyle(context)),
          const SizedBox(height: 8),
        ],
        Text(
          album.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: sleeveDisplay(compact ? 28 : 44, color: s.text),
        ),
        const SizedBox(height: 6),
        Text(
          album.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: sleeveBody(
            compact ? 15 : 16,
            weight: FontWeight.w600,
            color: s.mew,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _details(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: sleeveBody(13, color: s.dim),
        ),
        if (actions != null) ...[const SizedBox(height: 18), actions!],
      ],
    );
  }

  String _details() {
    final count = album.tracks.length;
    final total = album.totalDuration;
    return [
      if (album.year != null && album.year!.isNotEmpty) album.year!,
      '$count ${count == 1 ? 'track' : 'tracks'}',
      if (total > Duration.zero) formatDuration(total),
    ].join(' · ');
  }
}
