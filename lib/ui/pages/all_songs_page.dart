import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../core/models/track.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../widgets/edit_track_info_dialog.dart';
import '../widgets/library_navigation.dart';
import '../widgets/phone_header.dart';
import '../widgets/play_next.dart';
import '../widgets/sleeve_widgets.dart';
import '../widgets/track_row.dart';

/// Room left under a phone list for the floating mini player and tabs.
const double kPhoneDockClearance = 170;

class AllSongsPage extends StatefulWidget {
  const AllSongsPage({super.key});

  @override
  State<AllSongsPage> createState() => _AllSongsPageState();
}

class _AllSongsPageState extends State<AllSongsPage> {
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  /// [all] narrowed to songs whose title, artist or album contains every
  /// word typed into the filter, ignoring case.
  List<Track> _filtered(List<Track> all) {
    final words = _filter.text.toLowerCase().split(' ')
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return all;
    return [
      for (final t in all)
        if (words.every(
          (w) => '${t.title} ${t.artist} ${t.album}'.toLowerCase().contains(w),
        ))
          t,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryModel>();
    final player = context.watch<PlayerModel>();
    // Play all, Shuffle and a tapped row all play what is shown.
    final tracks = _filtered(library.sortedTracks);
    final filtering = _filter.text.trim().isNotEmpty;
    final current = player.currentTrack;
    final phone = isPhoneLayout(context);
    final summary =
        '${library.trackCount} songs · ${library.albums.length} albums';

    final list = library.isLoading
        ? const LoadingNote()
        : tracks.isEmpty && filtering
        ? Center(
            child: Text(
              'No songs match "${_filter.text.trim()}"',
              style: sleeveBody(14, color: SleeveColors.of(context).dim),
            ),
          )
        : tracks.isEmpty
        ? LibraryEmptyState(
            source: library.source.description,
            error: library.error,
          )
        : ListView.builder(
            padding: EdgeInsets.only(
              top: 4,
              bottom: phone ? kPhoneDockClearance : 8,
              left: phone ? 8 : 0,
              right: phone ? 8 : 0,
            ),
            itemCount: tracks.length,
            itemBuilder: (context, i) {
              final t = tracks[i];
              return TrackRow(
                leading: '${i + 1}',
                title: t.title,
                artist: t.artist,
                album: t.album,
                duration: t.duration,
                isCurrent: current == t,
                art: t,
                // Playing from this page queues the list exactly as it is
                // currently sorted.
                onPlay: () => player.playTracks(tracks, startIndex: i),
                onPlayNext: playNextAction(context, t),
                onAddToQueue: addToQueueAction(context, t),
                onGoToArtist: goToArtistAction(context, t),
                onEdit: editTrackAction(context, t),
                onReveal: revealAction(context, t),
              );
            },
          );

    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneHeader(
            title: 'Songs',
            subtitle: summary,
            trailing: const _SortControl(phone: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _FilterField(controller: _filter),
          ),
          if (tracks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: _PlayAllButtons(tracks: tracks, fillWidth: true),
            ),
          Expanded(child: list),
        ],
      );
    }

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 190, child: _FilterField(controller: _filter)),
        const SizedBox(width: 10),
        // Flexible so the buttons give way (ellipsising their labels) when
        // Now Playing squeezes the page.
        if (tracks.isNotEmpty) Flexible(child: _PlayAllButtons(tracks: tracks)),
        const SizedBox(width: 10),
        const _SortControl(),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final title = PageTitle(title: 'Songs', subtitle: summary);
            // Too narrow to share a line: the actions go under the title.
            if (box.maxWidth < 840) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 14), actions],
              );
            }
            // The buttons take the width they need and the title the rest:
            // "Songs" is short, and a squeezed "Shuf…" is no use.
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: title),
                const SizedBox(width: 16),
                actions,
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Expanded(
          child: Glass(
            borderRadius: BorderRadius.circular(26),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TrackListHeader(
                    showArt: true,
                    sortField: library.sortField,
                    sortDirection: library.sortDirection,
                  ),
                  Expanded(child: list),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Narrows the list as you type: a glass pill with a clear button.
class _FilterField extends StatelessWidget {
  final TextEditingController controller;

  const _FilterField({required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: s.hover,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: s.line),
      ),
      child: Row(
        children: [
          Icon(Icons.filter_list_rounded, size: 18, color: s.dim),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              style: sleeveBody(14, color: s.text),
              cursorColor: s.mew,
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Filter songs',
                hintStyle: sleeveBody(14, color: s.dim),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear filter',
              onPressed: controller.clear,
              icon: Icon(Icons.close_rounded, size: 16, color: s.dim),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// Play all and Shuffle, side by side.
class _PlayAllButtons extends StatelessWidget {
  final List<Track> tracks;

  /// When true the pair splits the row evenly, for the phone layout.
  final bool fillWidth;

  const _PlayAllButtons({required this.tracks, this.fillWidth = false});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerModel>();

    final play = PillButton(
      primary: true,
      icon: Icons.play_arrow_rounded,
      label: 'Play all',
      minHeight: fillWidth ? 48 : 40,
      onPressed: () => player.playTracks(tracks, startIndex: 0, shuffle: false),
    );
    final shuffle = PillButton(
      icon: Icons.shuffle_rounded,
      label: 'Shuffle',
      minHeight: fillWidth ? 48 : 40,
      onPressed: () => player.playTracks(tracks, shuffle: true),
    );

    if (!fillWidth) {
      return Row(
        mainAxisSize: MainAxisSize.min,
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

/// Sort field and direction in one menu. Every combination is a single
/// tap: two separate controls used to push the direction button off-screen
/// on a phone.
class _SortControl extends StatelessWidget {
  /// A round icon button instead of the labelled pill.
  final bool phone;

  const _SortControl({this.phone = false});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final library = context.watch<LibraryModel>();
    final field = library.sortField;
    final direction = library.sortDirection;

    return PopupMenuButton<(SortField, SortDirection)>(
      tooltip: 'Sort: ${field.label} ${_rangeFor(direction)}',
      initialValue: (field, direction),
      onSelected: (choice) => library.setSort(choice.$1, choice.$2),
      itemBuilder: (context) => [
        for (final f in SortField.values) ...[
          if (f != SortField.values.first) const PopupMenuDivider(height: 9),
          for (final d in SortDirection.values)
            PopupMenuItem(
              value: (f, d),
              height: phone ? 48 : 40,
              child: Row(
                children: [
                  Text(sortArrow(d), style: TextStyle(color: s.dim)),
                  const SizedBox(width: 12),
                  Text('${f.label}  ${_rangeFor(d)}'),
                ],
              ),
            ),
        ],
      ],
      child: phone
          ? Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: s.hover, shape: BoxShape.circle),
              child: Icon(Icons.sort_rounded, size: 22, color: s.text),
            )
          : Container(
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: s.hover,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: s.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sort_rounded, size: 18, color: s.dim),
                  const SizedBox(width: 8),
                  Text(
                    '${field.label} ${sortArrow(direction)}',
                    style: sleeveBody(
                      14,
                      weight: FontWeight.w500,
                      color: s.text,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  static String _rangeFor(SortDirection d) =>
      d == SortDirection.ascending ? 'A-Z' : 'Z-A';
}

/// What a page shows when the scan found nothing to list, or failed.
class LibraryEmptyState extends StatelessWidget {
  final String source;
  final String? error;

  const LibraryEmptyState({super.key, required this.source, this.error});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_rounded, size: 40, color: s.faint),
            const SizedBox(height: 12),
            Text(
              error == null ? 'No songs found' : "Couldn't read your library",
              style: sleeveDisplay(20, weight: FontWeight.w700, color: s.text),
            ),
            const SizedBox(height: 6),
            Text(
              error ?? 'Looked in $source',
              textAlign: TextAlign.center,
              style: sleeveBody(14, color: s.dim),
            ),
          ],
        ),
      ),
    );
  }
}
