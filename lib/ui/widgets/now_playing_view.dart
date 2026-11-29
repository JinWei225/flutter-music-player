import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../../platform/artwork_store.dart';
import '../album_palette.dart';
import '../sleeve.dart';
import 'album_art.dart';
import 'album_theme.dart';
import 'edit_track_info_dialog.dart';
import 'library_navigation.dart';
import 'lyrics_view.dart';
import 'player/queue_list.dart';
import 'player/seek_bar.dart';
import 'player/transport_buttons.dart';
import 'player/volume_control.dart';
import 'track_row.dart' show showTrackMenu, TrackAction;

/// Now Playing across the whole window, for desktop and tablet: the album's
/// colours and blurred cover behind everything, the cover and controls on
/// one side, the lyrics or the queue on a glass panel on the other. Opened
/// from the player bar or the docked panel; Esc or the Library button goes
/// back.
class NowPlayingView extends StatelessWidget {
  const NowPlayingView({super.key});

  /// Opens the view over [context]'s page. Going to an artist or album from
  /// inside it closes the view first, then moves the shell there.
  static Future<void> show(BuildContext context) {
    final nav = LibraryNavigation.maybeOf(context);
    final navigator = Navigator.of(context);
    return navigator.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) {
          const view = NowPlayingView();
          if (nav == null) return view;
          return LibraryNavigation(
            openArtist: (name) {
              navigator.pop();
              nav.openArtist(name);
            },
            openAlbum: (album) {
              navigator.pop();
              nav.openAlbum(album);
            },
            child: view,
          );
        },
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final track = player.currentTrack;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.space) {
          player.togglePlayPause();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AlbumTheme(
        track: track,
        builder: (context, palette) => Scaffold(
          backgroundColor: palette.background,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (track != null) _Backdrop(track: track),
              ColoredBox(color: Colors.black.withValues(alpha: 0.34)),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 16, 32, 28),
                  child: Column(
                    children: [
                      _Header(track: track),
                      const SizedBox(height: 24),
                      Expanded(
                        child: track == null
                            ? Center(
                                child: Text(
                                  'Nothing playing',
                                  style: sleeveBody(
                                    16,
                                    color: SleeveColors.of(context).dim,
                                  ),
                                ),
                              )
                            : _Body(track: track, palette: palette),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The cover, blurred into a glow of its own colours and held to just over
/// half its brightness, so a pale cover cannot wash out the white text and
/// light accent laid over it.
class _Backdrop extends StatelessWidget {
  final Track track;

  const _Backdrop({required this.track});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: ArtworkStore.instance.forTrack(track),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return const SizedBox.expand();
        return Opacity(
          opacity: 0.7,
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix(<double>[
              0.55, 0, 0, 0, 0, //
              0, 0.55, 0, 0, 0, //
              0, 0, 0.55, 0, 0, //
              0, 0, 0, 1, 0, //
            ]),
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: 90,
                  sigmaY: 90,
                  tileMode: TileMode.mirror,
                ),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 96,
                  gaplessPlayback: true,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Library button, where the music is playing from, and a track menu.
class _Header extends StatelessWidget {
  final Track? track;

  const _Header({required this.track});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final t = track;
    final edit = t == null ? null : editTrackAction(context, t);
    final reveal = t == null ? null : revealAction(context, t);
    final toArtist = t == null ? null : goToArtistAction(context, t);
    final nav = LibraryNavigation.maybeOf(context);
    final album = t == null
        ? null
        : context
              .read<LibraryModel>()
              .albums
              .where((a) => a.tracks.contains(t))
              .firstOrNull;

    return Row(
      children: [
        Glass(
          borderRadius: BorderRadius.circular(22),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 18, 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: s.text,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Library',
                      style: sleeveBody(
                        14,
                        weight: FontWeight.w500,
                        color: s.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: t == null
              ? const SizedBox.shrink()
              : Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: album == null || nav == null
                        ? null
                        : () => nav.openAlbum(album),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          Text(
                            'PLAYING FROM ALBUM',
                            style: sleeveBody(
                              11,
                              weight: FontWeight.w600,
                              color: s.dim,
                            ).copyWith(letterSpacing: 0.8),
                          ),
                          Text(
                            t.album,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sleeveBody(
                              15,
                              weight: FontWeight.w600,
                              color: s.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        if (t != null)
          Builder(
            builder: (context) => RoundIconButton(
              tooltip: 'Track options',
              icon: Icons.more_horiz_rounded,
              size: 44,
              iconSize: 24,
              color: s.text,
              background: s.hover,
              onPressed: () async {
                final box = context.findRenderObject() as RenderBox;
                final choice = await showTrackMenu(
                  context,
                  box.localToGlobal(Offset(0, box.size.height)),
                  playNext: false,
                  goToArtist: toArtist != null,
                  edit: edit != null,
                  reveal: reveal != null,
                );
                switch (choice) {
                  case TrackAction.goToArtist:
                    toArtist?.call();
                  case TrackAction.edit:
                    edit?.call();
                  case TrackAction.reveal:
                    reveal?.call();
                  case TrackAction.playNext || TrackAction.addToQueue || null:
                    break;
                }
              },
            ),
          )
        else
          const SizedBox(width: 44),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  final Track track;
  final AlbumPalette palette;

  const _Body({required this.track, required this.palette});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final player = context.watch<PlayerModel>();
    final toArtist = goToArtistAction(context, track);
    final queueLength = player.queueInPlayOrder.length;

    final side = LayoutBuilder(
      builder: (context, box) {
        // The cover takes what is left above the names and controls, up
        // to a comfortable size.
        final art = (box.maxHeight - 290).clamp(160.0, 460.0);
        final width = art < 360 ? 360.0 : art;
        return SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: AlbumArt(size: art, track: track, radius: 28),
              ),
              const SizedBox(height: 22),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveDisplay(36, color: s.text),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: toArtist,
                child: Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sleeveBody(16, weight: FontWeight.w500, color: s.soft),
                ),
              ),
              const SizedBox(height: 18),
              Glass(
                borderRadius: BorderRadius.circular(28),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                child: Column(
                  children: [
                    SeekBar(
                      remaining: true,
                      color: palette.accent,
                      timeColor: s.dim,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ShuffleButton(
                          size: 48,
                          color: s.soft,
                          accent: palette.accent,
                        ),
                        SkipButton.previous(size: 56, color: s.text),
                        PlayPauseButton(
                          size: 72,
                          fill: palette.accent,
                          onFill: palette.onAccent,
                          showShortcut: true,
                        ),
                        SkipButton.next(size: 56, color: s.text),
                        RepeatButton(
                          size: 48,
                          color: s.soft,
                          accent: palette.accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    VolumeControl(color: s.soft),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );

    final panel = Glass(
      borderRadius: BorderRadius.circular(34),
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UpNextTabs(
              trailing: '${player.currentQueuePosition + 1}/$queueLength',
              minHeight: 44,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: context.watch<LyricsToggle>().showLyrics
                  ? LyricsView(track: track, lineSize: 30)
                  : const QueueList(horizontalPadding: 8, rowMinHeight: 56),
            ),
          ],
        ),
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            side,
            const SizedBox(width: 48),
            Expanded(child: panel),
          ],
        ),
      ),
    );
  }
}
