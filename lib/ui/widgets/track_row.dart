import 'package:flutter/material.dart';

import '../../core/library/library_model.dart';
import '../../core/models/track.dart';
import '../sleeve.dart';
import '../theme.dart';
import 'album_art.dart';
import 'library_navigation.dart';
import 'phone_header.dart';
import 'player/transport_buttons.dart';
import 'sleeve_widgets.dart';

/// Width below which the album column is dropped, then the artist column.
/// Rows and their header both measure their own width against these, so the
/// two always agree without any flag being passed down. Below
/// [kHideArtistBelow] a row switches to the two-line phone layout.
const double kHideAlbumBelow = 640;
const double kHideArtistBelow = 460;

/// Relative widths of the text columns (2fr / 1.4fr / 1.4fr). They are flex
/// factors, not pixels, so title/artist/album keep the same proportions to
/// one another no matter how wide the window gets.
const int kTitleFlex = 20;
const int kArtistFlex = 14;
const int kAlbumFlex = 14;

/// Fixed columns either side of the text ones, and the gap between columns.
const double kNumberWidth = 32;
const double kArtSize = 40;
const double kTimeWidth = 52;
const double kActionsWidth = 40;
const double kColumnGap = 14;

/// Padding shared by [TrackRow] and [TrackListHeader] in the table layout.
const EdgeInsets kRowPadding = EdgeInsets.symmetric(
  horizontal: 10,
  vertical: 6,
);

/// `↑` / `↓` for a sort direction, as shown in the sort button and the
/// column heading.
String sortArrow(SortDirection d) => d == SortDirection.ascending ? '↑' : '↓';

/// One row in a track listing. [leading] is the row's index or track number.
///
/// When any of [onPlayNext], [onAddToQueue], [onGoToArtist], [onEdit] or
/// [onReveal] is given the row grows a menu -- reached by right-click, a
/// long press, or the `⋯` button that appears on hover -- with an entry for
/// each: queue the track next or last, open its artist, edit its tags, or
/// show its file.
class TrackRow extends StatefulWidget {
  final String leading;
  final String title;
  final String? artist;
  final String? album;
  final Duration? duration;
  final bool isCurrent;
  final VoidCallback onPlay;
  final VoidCallback? onPlayNext;
  final VoidCallback? onAddToQueue;
  final VoidCallback? onGoToArtist;
  final VoidCallback? onEdit;
  final VoidCallback? onReveal;

  /// Shows this track's cover beside the title. Left out where every row
  /// shares one cover, as on an album's page.
  final Track? art;

  const TrackRow({
    super.key,
    required this.leading,
    required this.title,
    required this.duration,
    required this.isCurrent,
    required this.onPlay,
    this.artist,
    this.album,
    this.onPlayNext,
    this.onAddToQueue,
    this.onGoToArtist,
    this.onEdit,
    this.onReveal,
    this.art,
  });

  bool get hasMenu =>
      onPlayNext != null ||
      onAddToQueue != null ||
      onGoToArtist != null ||
      onEdit != null ||
      onReveal != null;

  @override
  State<TrackRow> createState() => _TrackRowState();
}

class _TrackRowState extends State<TrackRow> {
  bool _hovered = false;

  Future<void> _showMenu(Offset at) async {
    final choice = await showTrackMenu(
      context,
      at,
      playNext: widget.onPlayNext != null,
      addToQueue: widget.onAddToQueue != null,
      goToArtist: widget.onGoToArtist != null,
      edit: widget.onEdit != null,
      reveal: widget.onReveal != null,
    );
    switch (choice) {
      case TrackAction.playNext:
        widget.onPlayNext?.call();
      case TrackAction.addToQueue:
        widget.onAddToQueue?.call();
      case TrackAction.goToArtist:
        widget.onGoToArtist?.call();
      case TrackAction.edit:
        widget.onEdit?.call();
      case TrackAction.reveal:
        widget.onReveal?.call();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final phone = constraints.maxWidth < kHideArtistBelow;
        final showAlbum =
            widget.album != null && constraints.maxWidth >= kHideAlbumBelow;
        final showArtist = widget.artist != null && !phone;
        // Columns that do not fit move under the title instead of
        // disappearing altogether: "artist · album" on a phone.
        final subtitle = [
          if (widget.artist != null && !showArtist) widget.artist!,
          if (widget.album != null && !showAlbum) widget.album!,
        ].join(' · ');

        final current = widget.isCurrent;
        final fg = current ? s.mew : s.text;

        final Widget marker = current
            ? const Center(child: PlayingBars())
            : _hovered
            ? Tooltip(
                message: 'Play',
                child: Icon(Icons.play_arrow_rounded, size: 20, color: s.text),
              )
            : Text(
                widget.leading,
                textAlign: TextAlign.center,
                style: sleeveBody(
                  13,
                  color: s.faint,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              );

        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sleeveBody(14, weight: FontWeight.w600, color: fg),
            ),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sleeveBody(12, color: s.dim),
              ),
          ],
        );

        final time = Text(
          formatDuration(widget.duration),
          textAlign: TextAlign.right,
          style: sleeveBody(
            phone ? 12 : 13,
            color: s.dim,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        );

        final art = widget.art == null
            ? null
            : AlbumArt(size: kArtSize, track: widget.art, radius: 8);

        final Widget row;
        if (phone) {
          row = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                if (art != null) ...[
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      art,
                      if (current)
                        Container(
                          width: kArtSize,
                          height: kArtSize,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Center(
                            child: PlayingBars(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                ] else ...[
                  SizedBox(width: 28, child: marker),
                  const SizedBox(width: 10),
                ],
                Expanded(child: title),
                const SizedBox(width: 10),
                time,
              ],
            ),
          );
        } else {
          Widget column(String text, int flex) => Expanded(
            flex: flex,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sleeveBody(13, color: s.dim),
            ),
          );
          row = Padding(
            padding: kRowPadding,
            child: Row(
              children: [
                SizedBox(width: kNumberWidth, child: marker),
                const SizedBox(width: kColumnGap),
                if (art != null) ...[art, const SizedBox(width: kColumnGap)],
                Expanded(flex: kTitleFlex, child: title),
                if (showArtist) ...[
                  const SizedBox(width: kColumnGap),
                  column(widget.artist!, kArtistFlex),
                ],
                if (showAlbum) ...[
                  const SizedBox(width: kColumnGap),
                  column(widget.album!, kAlbumFlex),
                ],
                const SizedBox(width: kColumnGap),
                SizedBox(width: kTimeWidth, child: time),
                const SizedBox(width: kColumnGap),
                SizedBox(
                  width: kActionsWidth,
                  height: kActionsWidth,
                  child: _hovered && widget.hasMenu
                      ? _MoreButton(onShowMenu: _showMenu)
                      : null,
                ),
              ],
            ),
          );
        }

        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            // There is no selection concept in the list, so a single tap plays
            // rather than doing nothing.
            onTap: widget.onPlay,
            onSecondaryTapUp: widget.hasMenu
                ? (d) => _showMenu(d.globalPosition)
                : null,
            onLongPressStart: widget.hasMenu
                ? (d) => _showMenu(d.globalPosition)
                : null,
            // Opaque so the gaps between columns and the padding count as the
            // row, not just the text.
            behavior: HitTestBehavior.opaque,
            child: Container(
              decoration: BoxDecoration(
                color: current
                    ? s.mewSoft
                    : _hovered
                    ? s.hover
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: row,
            ),
          ),
        );
      },
    );
  }
}

class _MoreButton extends StatelessWidget {
  final ValueChanged<Offset> onShowMenu;

  const _MoreButton({required this.onShowMenu});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Builder(
      builder: (context) => RoundIconButton(
        tooltip: 'More',
        icon: Icons.more_horiz_rounded,
        size: kActionsWidth,
        iconSize: 20,
        color: s.text,
        background: s.hover,
        onPressed: () {
          final box = context.findRenderObject() as RenderBox;
          onShowMenu(box.localToGlobal(Offset(0, box.size.height)));
        },
      ),
    );
  }
}

/// What the row menu can do.
enum TrackAction { playNext, addToQueue, goToArtist, edit, reveal }

/// Shows the row menu at [at], with the entries asked for. Returns the
/// chosen action, or null when dismissed.
Future<TrackAction?> showTrackMenu(
  BuildContext context,
  Offset at, {
  bool playNext = true,
  bool addToQueue = false,
  bool goToArtist = false,
  bool edit = false,
  bool reveal = false,
}) {
  final s = SleeveColors.of(context);
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final height = isPhoneLayout(context) ? 48.0 : 40.0;

  PopupMenuItem<TrackAction> item(
    TrackAction value,
    IconData icon,
    String label,
  ) => PopupMenuItem(
    value: value,
    height: height,
    child: Row(
      children: [
        Icon(icon, size: 18, color: s.dim),
        const SizedBox(width: 12),
        Text(label),
      ],
    ),
  );

  return showMenu<TrackAction>(
    context: context,
    position: RelativeRect.fromRect(
      at & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    constraints: const BoxConstraints(minWidth: 220),
    items: [
      if (playNext)
        item(TrackAction.playNext, Icons.playlist_play_rounded, 'Play next'),
      if (addToQueue)
        item(TrackAction.addToQueue, Icons.queue_music_rounded, 'Add to queue'),
      if (goToArtist)
        item(TrackAction.goToArtist, Icons.person_rounded, 'Go to artist'),
      if ((playNext || addToQueue || goToArtist) && (edit || reveal))
        const PopupMenuDivider(height: 9),
      if (edit) item(TrackAction.edit, Icons.edit_rounded, 'Edit info…'),
      if (reveal)
        item(
          TrackAction.reveal,
          Icons.folder_open_rounded,
          'Show in $fileManagerName',
        ),
    ],
  );
}

/// The column headings over a track table, lined up with [TrackRow]'s
/// columns, with the sorted column marked by an arrow.
class TrackListHeader extends StatelessWidget {
  final bool showArtist;
  final bool showAlbum;

  /// Leaves room for the covers that rows show beside their titles.
  final bool showArt;
  final SortField? sortField;
  final SortDirection sortDirection;

  const TrackListHeader({
    super.key,
    this.showArtist = true,
    this.showAlbum = true,
    this.showArt = false,
    this.sortField,
    this.sortDirection = SortDirection.ascending,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final style = sectionLabelStyle(context);
    String heading(String name, SortField field) =>
        sortField == field ? '$name ${sortArrow(sortDirection)}' : name;

    return LayoutBuilder(
      builder: (context, constraints) {
        final album = showAlbum && constraints.maxWidth >= kHideAlbumBelow;
        final artist = showArtist && constraints.maxWidth >= kHideArtistBelow;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: kRowPadding,
              child: DefaultTextStyle.merge(
                style: style,
                child: Row(
                  children: [
                    const SizedBox(
                      width: kNumberWidth,
                      child: Text('#', textAlign: TextAlign.center),
                    ),
                    const SizedBox(width: kColumnGap),
                    if (showArt) const SizedBox(width: kArtSize + kColumnGap),
                    Expanded(
                      flex: kTitleFlex,
                      child: Text(heading('TITLE', SortField.title)),
                    ),
                    if (artist) ...[
                      const SizedBox(width: kColumnGap),
                      Expanded(
                        flex: kArtistFlex,
                        child: Text(heading('ARTIST', SortField.artist)),
                      ),
                    ],
                    if (album) ...[
                      const SizedBox(width: kColumnGap),
                      Expanded(
                        flex: kAlbumFlex,
                        child: Text(heading('ALBUM', SortField.album)),
                      ),
                    ],
                    const SizedBox(width: kColumnGap),
                    const SizedBox(
                      width: kTimeWidth,
                      child: Text('TIME', textAlign: TextAlign.right),
                    ),
                    const SizedBox(width: kColumnGap + kActionsWidth),
                  ],
                ),
              ),
            ),
            Divider(color: s.glassRim, height: 1),
          ],
        );
      },
    );
  }
}
