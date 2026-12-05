import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/library/command_search.dart';
import '../core/library/library_links.dart';
import '../core/library/library_model.dart';
import '../core/models/album.dart';
import '../core/models/artist.dart';
import '../core/player/player_model.dart';
import '../platform/app_links.dart';
import '../platform/library_folders.dart';
import 'breakpoints.dart';
import 'pages/album_detail_page.dart';
import 'pages/albums_page.dart';
import 'pages/artist_detail_page.dart';
import 'pages/artists_page.dart';
import 'pages/all_songs_page.dart';
import 'pages/home_page.dart';
import 'sleeve.dart';
import 'theme.dart';
import 'widgets/command_prompt.dart';
import 'widgets/library_navigation.dart';
import 'widgets/manage_folders_dialog.dart';
import 'widgets/mini_player.dart';
import 'widgets/now_playing_panel.dart';
import 'widgets/now_playing_view.dart';
import 'widgets/player_bar.dart';
import 'widgets/sleeve_widgets.dart';

enum _Section { home, allSongs, albums, artists }

/// Slide-over width on medium layouts; docked width above them.
const double _kPanelWidthMedium = 320;
const double _kPanelWidthWide = 340;

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  _Section _section = _Section.home;
  Album? _openAlbum;

  /// The artist whose page is open in Artists, by name: tag edits regroup
  /// the library, so the [Artist] object itself would go stale.
  String? _openArtist;

  /// Null until the user toggles the right sidebar, at which point their
  /// choice sticks. Until then the panel follows [_sidePanelOpen]'s default.
  bool? _sidePanelChoice;

  /// Which view the right sidebar shows when open.
  SidePanelMode _sidePanelMode = SidePanelMode.queue;

  /// Holds focus for the app so the Space shortcut works without the user
  /// having to click anything first.
  final FocusNode _focusNode = FocusNode();

  /// The header's command prompt (desktop only). The shell owns it so it
  /// can focus it on launch and on `/`, and leave Space alone while it is
  /// being typed into.
  final FocusNode _promptFocus = FocusNode(debugLabel: 'command prompt');

  /// What is typed into the header prompt; a `mewsic://search` link fills
  /// it in.
  final TextEditingController _promptText = TextEditingController();

  /// The prompt takes focus once, on the first wide build, so a freshly
  /// opened app can be typed into straight away. Only where there is a
  /// keyboard to type with: on a tablet it would pop the on-screen keyboard
  /// up over half the library the moment the app opens.
  bool _promptFocusedOnLaunch = Platform.isAndroid || Platform.isIOS;

  /// A link that names something in the library, waiting for the first
  /// scan to finish so it can be looked up.
  LibraryLink? _waiting;

  late final LibraryModel _library = context.read<LibraryModel>();

  @override
  void initState() {
    super.initState();
    _library.addListener(_runWaiting);
    AppLinks.instance.listener = _onLink;
  }

  @override
  void dispose() {
    AppLinks.instance.listener = null;
    _library.removeListener(_runWaiting);
    _focusNode.dispose();
    _promptFocus.dispose();
    _promptText.dispose();
    super.dispose();
  }

  // --- mewsic:// links ------------------------------------------------------

  void _onLink(LibraryLink link) {
    if (link.needsLibrary) {
      _waiting = link;
      _runWaiting();
    } else {
      _run(link);
    }
  }

  /// Carries out the waiting link once the library can say whether it has
  /// what the link names.
  void _runWaiting() {
    final link = _waiting;
    if (link == null || !mounted) return;
    if (_library.isLoading || !_library.hasLoaded) return;
    _waiting = null;
    _run(link);
  }

  void _run(LibraryLink link) {
    switch (link) {
      case AlbumLink():
        _runAlbum(link);
      case SongLink():
        _runSong(link);
      case ControlLink():
        _runControl(link);
      case SearchLink(:final query):
        _openPrompt(query);
    }
  }

  /// Opens or plays the album a link names. A link from Spotlight or Raycast
  /// can name an album that has since been renamed or removed; that is said
  /// rather than silently ignored.
  void _runAlbum(AlbumLink link) {
    final album = link.findIn(_library.albums);
    if (album == null) {
      _say('No album called "${link.name}" any more');
      return;
    }
    final verb = switch (link.action) {
      AlbumAction.open => null,
      AlbumAction.play => CommandVerb.play,
      AlbumAction.shuffle => CommandVerb.shuffle,
      AlbumAction.next => CommandVerb.next,
    };
    if (verb != null) {
      // Played as if picked from the prompt; the page stays where it was.
      runCommand(
        context,
        verb,
        CommandMatch(
          kind: MatchKind.album,
          label: album.name,
          tracks: album.tracks,
          album: album,
          score: 0,
        ),
      );
      return;
    }
    setState(() {
      _section = _Section.albums;
      _openAlbum = album;
    });
    _focusNode.requestFocus();
  }

  /// Plays a song from its album, or queues just the song, as picking it in
  /// the prompt would.
  void _runSong(SongLink link) {
    final found = link.findIn(_library.albums);
    if (found == null) {
      _say('That song is no longer in the library');
      return;
    }
    final (album, index) = found;
    runCommand(
      context,
      link.action == SongAction.next ? CommandVerb.next : CommandVerb.play,
      CommandMatch(
        kind: MatchKind.song,
        label: album.tracks[index].title,
        tracks: album.tracks,
        startIndex: index,
        album: album,
        score: 0,
      ),
    );
  }

  /// Gives the player a command, then, when the link carried an id, waits
  /// for the command to show in the player before reporting the id back.
  /// The player calls are not awaited for that: starting playback only
  /// completes once playback stops again.
  Future<void> _runControl(ControlLink link) async {
    final player = context.read<PlayerModel>();
    final wasPlaying = player.isPlaying;
    final wasTrack = player.currentTrack;
    final wasPosition = player.currentQueuePosition;
    var patience = const Duration(seconds: 3);
    final bool Function() done;
    switch (link.action) {
      case ControlAction.playPause:
        player.togglePlayPause();
        done = () => player.isPlaying != wasPlaying || !player.hasTrack;
      case ControlAction.next:
        player.next();
        // At the end of the list with repeat off, next pauses instead.
        done = () =>
            player.currentQueuePosition != wasPosition ||
            player.isPlaying != wasPlaying ||
            !player.hasTrack;
      case ControlAction.previous:
        player.previous();
        // Restarting the song it is already on changes nothing to watch.
        patience = const Duration(milliseconds: 500);
        done = () =>
            player.currentQueuePosition != wasPosition || !player.hasTrack;
      case ControlAction.shuffle:
        player.toggleShuffle();
        done = () => true;
      case ControlAction.shuffleAll:
        player.playTracks(_library.sortedTracks, shuffle: true);
        done = () =>
            (player.isPlaying && player.currentTrack != wasTrack) ||
            _library.trackCount == 0;
    }
    final id = link.id;
    if (id == null) return;
    await _until(player, done, patience);
    AppLinks.instance.handled.value = id;
  }

  /// Completes once [done] holds, checked whenever [source] changes, or
  /// after [patience] at the latest.
  static Future<void> _until(
    Listenable source,
    bool Function() done,
    Duration patience,
  ) {
    if (done()) return Future.value();
    final reached = Completer<void>();
    void check() {
      if (done() && !reached.isCompleted) reached.complete();
    }

    source.addListener(check);
    return reached.future
        .timeout(patience, onTimeout: () {})
        .whenComplete(() => source.removeListener(check));
  }

  void _say(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// The prompt with [query] typed in and its matches showing: the header
  /// line's on a wide window, the sheet on a narrow one.
  void _openPrompt(String query) {
    if (_promptFocus.context != null) {
      _promptText.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
      _promptFocus.requestFocus();
    } else {
      CommandSheet.show(context, query: query);
    }
  }

  /// Open by default only where it does not crowd the library, and only once
  /// there is something to show.
  bool _sidePanelOpen(double width, PlayerModel player) =>
      _sidePanelChoice ?? (width >= kExpandedBreakpoint && player.hasTrack);

  void _toggleSidePanel(double width, SidePanelMode mode) {
    final player = context.read<PlayerModel>();
    final open = _sidePanelOpen(width, player);
    setState(() {
      if (open && _sidePanelMode == mode) {
        _sidePanelChoice = false;
      } else {
        _sidePanelMode = mode;
        _sidePanelChoice = true;
      }
    });
    _focusNode.requestFocus();
  }

  void _closeSidePanel() {
    setState(() => _sidePanelChoice = false);
    _focusNode.requestFocus();
  }

  void _select(_Section section) {
    setState(() {
      _section = section;
      // Leaving and re-entering Albums should land on the grid, not the last
      // album the user happened to open.
      if (section == _Section.albums) _openAlbum = null;
      if (section == _Section.artists) _openArtist = null;
    });
    _focusNode.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Keys typed into the prompt bubble up here too; they are text, not
    // shortcuts. (The prompt itself turns Space into play/pause while it
    // is empty.)
    if (_promptFocus.hasFocus) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final searchChord =
        event.logicalKey == LogicalKeyboardKey.keyK &&
        (keys.isMetaPressed || keys.isControlPressed);
    if (searchChord ||
        (event.logicalKey == LogicalKeyboardKey.slash &&
            _promptFocus.context != null)) {
      _openPrompt('');
      return KeyEventResult.handled;
    }
    if (event.logicalKey != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    context.read<PlayerModel>().togglePlayPause();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return LibraryNavigation(
      openArtist: _showArtist,
      openAlbum: _showAlbum,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _onKey,
        // A picture of itself while Now Playing slides over it.
        child: SnapshotWidget(
          controller: NowPlayingView.slideSnapshots,
          child: LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth < kCompactBreakpoint
                ? _buildCompact()
                : _buildWide(context, constraints.maxWidth),
          ),
        ),
      ),
    );
  }

  void _showArtist(String name) {
    setState(() {
      _section = _Section.artists;
      _openArtist = name;
    });
    _focusNode.requestFocus();
  }

  void _showAlbum(Album album) {
    setState(() {
      _section = _Section.albums;
      _openAlbum = album;
    });
    _focusNode.requestFocus();
  }

  // --- desktop / tablet -----------------------------------------------------

  Widget _buildWide(BuildContext context, double width) {
    final player = context.watch<PlayerModel>();
    final medium = width < kMediumBreakpoint;
    final open = _sidePanelOpen(width, player);
    final activePanel = open ? _sidePanelMode : null;
    if (!_promptFocusedOnLaunch) {
      _promptFocusedOnLaunch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _promptFocus.context != null) _promptFocus.requestFocus();
      });
    }

    const gap = 12.0;

    final main = Padding(
      padding: EdgeInsets.fromLTRB(medium ? 8 : 20, 8, medium ? 4 : 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SearchField(
            prompt: CommandPrompt(
              focusNode: _promptFocus,
              controller: _promptText,
              onFinished: () => _focusNode.requestFocus(),
            ),
          ),
          const SizedBox(height: 24),
          Expanded(child: _buildBody()),
        ],
      ),
    );

    final panels = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sidebar(
          section: _section,
          onSelect: _select,
          compact: medium,
        ),
        const SizedBox(width: gap),
        Expanded(child: main),
        if (!medium && open) ...[
          const SizedBox(width: gap),
          NowPlayingPanel(
            width: _kPanelWidthWide,
            mode: _sidePanelMode,
            onClose: _closeSidePanel,
            docked: true,
          ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(gap),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: medium
                      ? _SlideOver(
                          open: open,
                          onDismiss: _closeSidePanel,
                          panel: NowPlayingPanel(
                            width: _kPanelWidthMedium,
                            mode: _sidePanelMode,
                            onClose: _closeSidePanel,
                          ),
                          child: panels,
                        )
                      : panels,
                ),
                const SizedBox(height: gap),
                PlayerBar(
                  activePanel: activePanel,
                  onToggleQueue: () =>
                      _toggleSidePanel(width, SidePanelMode.queue),
                  onToggleLyrics: () =>
                      _toggleSidePanel(width, SidePanelMode.lyrics),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- phone ----------------------------------------------------------------

  Widget _buildCompact() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: AmbientBackdrop(
        child: SafeArea(bottom: false, child: _buildBody()),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MiniPlayer(),
              const SizedBox(height: 10),
              _PhoneTabs(section: _section, onSelect: _select),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_section == _Section.home) {
      return HomePage(
        onOpenAlbum: _showAlbum,
        onShowAlbums: () => _select(_Section.albums),
        onShowSongs: () => _select(_Section.allSongs),
      );
    }
    if (_section == _Section.allSongs) return const AllSongsPage();
    if (_section == _Section.artists) {
      final artist = _currentOpenArtist();
      if (artist != null) {
        return ArtistDetailPage(
          artist: artist,
          onBack: () => setState(() => _openArtist = null),
          onOpenAlbum: _showAlbum,
        );
      }
      return ArtistsPage(onOpenArtist: (a) => _showArtist(a.name));
    }
    final album = _currentOpenAlbum();
    if (album != null) {
      return AlbumDetailPage(
        album: album,
        onBack: () => setState(() => _openAlbum = null),
      );
    }
    return AlbumsPage(onOpenAlbum: (a) => setState(() => _openAlbum = a));
  }

  /// The open album as the library now has it. Editing a track's tags
  /// regroups the albums, so the object opened earlier can go stale -- or,
  /// if the album was renamed out from under the page, vanish, in which case
  /// the list is shown instead.
  /// The open artist as the library now has them, or null (showing the
  /// list) if they are no longer in it.
  Artist? _currentOpenArtist() {
    final name = _openArtist;
    if (name == null) return null;
    for (final a in context.watch<LibraryModel>().artists) {
      if (a.name == name) return a;
    }
    return null;
  }

  Album? _currentOpenAlbum() {
    final opened = _openAlbum;
    if (opened == null) return null;
    for (final a in context.watch<LibraryModel>().albums) {
      if (a.key == opened.key) return a;
    }
    return null;
  }
}

/// Panel that slides in from the right over [child], behind a scrim that
/// dismisses it. Both stay in the tree so the motion can animate.
class _SlideOver extends StatelessWidget {
  final bool open;
  final VoidCallback onDismiss;
  final Widget panel;
  final Widget child;

  const _SlideOver({
    required this.open,
    required this.onDismiss,
    required this.panel,
    required this.child,
  });

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    return PopScope(
      // The Android back gesture closes the panel before it leaves the app.
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onDismiss();
      },
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          child,
          IgnorePointer(
            ignoring: !open,
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: _duration,
              child: GestureDetector(
                onTap: onDismiss,
                child: Container(color: s.ink.withValues(alpha: 0.5)),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: _duration,
            curve: Curves.easeOutCubic,
            top: 0,
            bottom: 0,
            // Flush with the window's outer padding when open.
            right: open ? 0 : -_kPanelWidthMedium - 24,
            child: panel,
          ),
        ],
      ),
    );
  }
}

/// The glass search pill over the page, holding the play-by-name prompt.
class _SearchField extends StatelessWidget {
  final Widget prompt;

  const _SearchField({required this.prompt});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Glass(
        borderRadius: BorderRadius.circular(23),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: prompt,
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final _Section section;
  final ValueChanged<_Section> onSelect;

  /// Icons only, for widths where the labels would crowd the library.
  final bool compact;

  const _Sidebar({
    required this.section,
    required this.onSelect,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final library = context.watch<LibraryModel>();
    final themeController = context.watch<ThemeController>();
    final mode = themeController.mode;

    final items = [
      _NavItem(
        icon: Icons.home_rounded,
        label: 'Home',
        selected: section == _Section.home,
        compact: compact,
        onTap: () => onSelect(_Section.home),
      ),
      const SizedBox(height: 2),
      _NavItem(
        icon: Icons.music_note_rounded,
        label: 'Songs',
        count: library.trackCount,
        selected: section == _Section.allSongs,
        compact: compact,
        onTap: () => onSelect(_Section.allSongs),
      ),
      const SizedBox(height: 2),
      _NavItem(
        icon: Icons.album_rounded,
        label: 'Albums',
        count: library.albums.length,
        selected: section == _Section.albums,
        compact: compact,
        onTap: () => onSelect(_Section.albums),
      ),
      const SizedBox(height: 2),
      _NavItem(
        icon: Icons.person_rounded,
        label: 'Artists',
        count: library.artists.length,
        selected: section == _Section.artists,
        compact: compact,
        onTap: () => onSelect(_Section.artists),
      ),
    ];

    return SizedBox(
      width: compact ? 72 : 232,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 4,
          vertical: 18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 8),
              child: compact
                  ? const Center(child: MewsicMark(size: 30))
                  : Row(
                      children: [
                        const MewsicMark(size: 28),
                        const SizedBox(width: 10),
                        Text(
                          'mewsic',
                          style: sleeveDisplay(24, color: s.text),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 22),
            ...items,
            if (!compact && context.watch<LibraryFolders>().supported) ...[
              const SizedBox(height: 22),
              const Expanded(child: _LibraryFolders()),
              const SizedBox(height: 12),
            ] else
              const Spacer(),
            if (compact) ...[
              if (context.watch<LibraryFolders>().supported) ...[
                Center(
                  child: IconButton(
                    onPressed: () => ManageFoldersDialog.show(context),
                    icon: const Icon(Icons.folder_rounded, size: 20),
                    tooltip: 'Manage folders',
                    color: s.dim,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Center(
                child: IconButton(
                  onPressed: themeController.cycle,
                  icon: Icon(ThemeController.icon(mode), size: 20),
                  tooltip: 'Theme: ${ThemeController.label(mode)}',
                  color: s.dim,
                ),
              ),
            ] else
              _ThemeSwitch(
                mode: mode,
                onChanged: themeController.setMode,
              ),
          ],
        ),
      ),
    );
  }
}

/// Where the library is read from, under the sidebar's sections: a scrollable
/// list of active/muted folders (clicking any opens Manage Folders), quick
/// rescan and manage actions, and Add folder.
class _LibraryFolders extends StatelessWidget {
  const _LibraryFolders();

  Future<void> _add(BuildContext context, LibraryFolders folders) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final result = await folders.add();
    final message = switch (result) {
      AddFolderResult.alreadyIncluded =>
        'That folder is already in your library',
      AddFolderResult.failed => "Couldn't add that folder",
      AddFolderResult.added || AddFolderResult.cancelled => null,
    };
    if (message != null) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final folders = context.watch<LibraryFolders>();
    if (!folders.supported) return const SizedBox.shrink();
    final entries = folders.entries;

    Widget folderRow(LibraryFolderEntry entry) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => ManageFoldersDialog.show(context),
          child: Row(
            children: [
              const SizedBox(width: 4),
              Icon(
                entry.enabled
                    ? Icons.folder_rounded
                    : Icons.folder_off_rounded,
                size: 18,
                color: entry.enabled ? s.dim : s.faint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: entry.enabled
                      ? entry.path
                      : '${entry.path} (muted)',
                  child: Text(
                    LibraryFolders.shortPath(entry.path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sleeveBody(
                      13,
                      color: entry.enabled ? s.soft : s.faint,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove from library',
                onPressed: () => folders.remove(entry.path),
                icon: Icon(Icons.close_rounded, size: 15, color: s.dim),
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text('FOLDERS', style: sectionLabelStyle(context)),
                ),
                IconButton(
                  tooltip: 'Rescan library',
                  onPressed: folders.rescan,
                  icon: Icon(Icons.refresh_rounded, size: 16, color: s.dim),
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  tooltip: 'Manage folders',
                  onPressed: () => ManageFoldersDialog.show(context),
                  icon: Icon(Icons.tune_rounded, size: 16, color: s.dim),
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries) folderRow(entry),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: TextButton.icon(
                      onPressed: () => _add(context, folders),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 34),
                        foregroundColor: s.dim,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        'Add folder',
                        style: sleeveBody(
                          13,
                          weight: FontWeight.w500,
                          color: s.dim,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Light / Dark / Auto as three segments.
class _ThemeSwitch extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  const _ThemeSwitch({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    Widget segment(ThemeMode m) {
      final on = m == mode;
      return Expanded(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          label: '${ThemeController.label(m)} theme',
          excludeSemantics: true,
          child: Tooltip(
            message: m == ThemeMode.system
                ? 'Follow the system'
                : '${ThemeController.label(m)} theme',
            child: Material(
              color: on ? s.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(m),
                child: SizedBox(
                  height: 36,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        ThemeController.icon(m),
                        size: 15,
                        color: on ? s.text : s.dim,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          ThemeController.label(m),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: sleeveBody(
                            13,
                            weight: on ? FontWeight.w600 : FontWeight.w500,
                            color: on ? s.text : s.dim,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: s.hover,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          segment(ThemeMode.light),
          const SizedBox(width: 4),
          segment(ThemeMode.dark),
          const SizedBox(width: 4),
          segment(ThemeMode.system),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int? count;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final fg = selected ? s.mew : s.soft;

    final Widget content = compact
        ? Tooltip(
            message: label,
            child: SizedBox(
              height: 44,
              child: Icon(icon, size: 22, color: fg),
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sleeveBody(
                      14,
                      weight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: fg,
                    ),
                  ),
                ),
                if (count != null)
                  Text('$count', style: sleeveBody(13, color: s.faint)),
              ],
            ),
          );

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? s.mewSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// The phone's section tabs in a floating glass capsule.
class _PhoneTabs extends StatelessWidget {
  final _Section section;
  final ValueChanged<_Section> onSelect;

  const _PhoneTabs({required this.section, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);

    Widget tab(String label, IconData icon, _Section target) {
      final selected = section == target;
      final fg = selected ? s.mew : s.dim;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? s.mewSoft : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelect(target),
              child: SizedBox(
                height: 52,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 22, color: fg),
                    Text(
                      label,
                      style: sleeveBody(
                        11,
                        weight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Frosted a little lighter than the mini player above it, whose album
    // tint is at 78%. The theme's own dark wash is near clear, which lets
    // the rows scrolling under the tabs show through sharp; the light one
    // is already dense enough.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Glass(
      borderRadius: BorderRadius.circular(32),
      tint: dark ? s.surface.withValues(alpha: 0.62) : null,
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          tab('Home', Icons.home_rounded, _Section.home),
          const SizedBox(width: 4),
          tab('Songs', Icons.music_note_rounded, _Section.allSongs),
          const SizedBox(width: 4),
          tab('Albums', Icons.album_rounded, _Section.albums),
          const SizedBox(width: 4),
          tab('Artists', Icons.person_rounded, _Section.artists),
        ],
      ),
    );
  }
}
