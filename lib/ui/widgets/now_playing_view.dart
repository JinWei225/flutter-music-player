import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../album_palette.dart';
import '../blurred_cover.dart';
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

  /// Holds the library still as a picture while the view slides in over it
  /// or out from it; the library wraps itself in a [SnapshotWidget] with
  /// this controller.
  ///
  /// Both are mostly glass, and every glass panel blurs what is behind it
  /// afresh on each frame. Painting the library and the view in full on
  /// every frame of the slide took longer than a frame lasts, so the slide
  /// stuttered; with the library as one picture, only the view is painted.
  /// The view itself stays live: a picture of it would be taken on its
  /// first frame, before its cover has loaded, and slide in without it.
  ///
  /// Off on macOS, where the library's glass would then be drawn into a
  /// picture of its own, and glass in a layer of its own has gone wrong on
  /// macOS Impeller before (see the note on the transition below).
  static final slideSnapshots = SnapshotController();

  /// Opens the view over [context]'s page. Going to an artist or album from
  /// inside it closes the view first, then moves the shell there.
  static Future<void> show(BuildContext context) {
    final nav = LibraryNavigation.maybeOf(context);
    final navigator = Navigator.of(context);
    final route = PageRouteBuilder<void>(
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
      // Slides up from the bottom; deliberately no fade. A fade puts the
      // view in a layer of its own, and the glass panel inside it then
      // copies the window behind that layer. On macOS Impeller that copy
      // fails between the window's 10-bit wide-colour surface and the
      // layer's 8-bit texture, which flashed the window black on every
      // frame of opening and closing.
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
    final opened = navigator.push(route);
    if (!Platform.isMacOS) {
      void follow(AnimationStatus status) =>
          slideSnapshots.allowSnapshotting = status.isAnimating;
      route.animation!.addStatusListener(follow);
      follow(route.animation!.status);
    }
    return opened;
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
              // The cover, blurred into a glow of its own colours and held
              // to just over half its brightness, so a pale cover cannot
              // wash out the white text and light accent laid over it.
              if (track != null)
                BlurredCover(track: track, brightness: 0.55, opacity: 0.7),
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
        final art = (box.maxHeight - 280).clamp(160.0, 460.0);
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
              SeekBar(
                remaining: true,
                color: palette.accent,
                timeColor: s.dim,
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 8),
              VolumeControl(color: s.soft),
            ],
          ),
        );
      },
    );

    // No fill behind the queue and lyrics, and no line: the gap alone
    // parts them from the cover and controls.
    final panel = Padding(
      padding: const EdgeInsets.fromLTRB(0, 22, 0, 22),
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
