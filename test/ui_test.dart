import 'dart:io';

import 'package:custom_music_player/core/library/command_search.dart';
import 'package:custom_music_player/core/library/library_model.dart';
import 'package:custom_music_player/core/library/recent_albums.dart';
import 'package:custom_music_player/core/models/album.dart';
import 'package:custom_music_player/core/player/player_model.dart';
import 'package:custom_music_player/platform/app_links.dart';
import 'package:custom_music_player/platform/library_folders.dart';
import 'package:custom_music_player/platform/lrclib_client.dart';
import 'package:custom_music_player/platform/lyrics_store.dart';
import 'package:custom_music_player/platform/settings_store.dart';
import 'package:custom_music_player/ui/pages/album_detail_page.dart';
import 'package:custom_music_player/ui/pages/albums_page.dart';
import 'package:custom_music_player/ui/pages/artist_detail_page.dart';
import 'package:custom_music_player/ui/pages/artists_page.dart';
import 'package:custom_music_player/ui/pages/all_songs_page.dart';
import 'package:custom_music_player/ui/pages/home_page.dart';
import 'package:custom_music_player/ui/shell.dart';
import 'package:custom_music_player/ui/theme.dart';
import 'package:custom_music_player/ui/widgets/album_art.dart';
import 'package:custom_music_player/ui/widgets/album_card.dart';
import 'package:custom_music_player/ui/widgets/command_prompt.dart';
import 'package:custom_music_player/ui/widgets/edit_track_info_dialog.dart';
import 'package:custom_music_player/ui/widgets/lyrics_view.dart';
import 'package:custom_music_player/ui/widgets/manage_folders_dialog.dart';
import 'package:custom_music_player/ui/widgets/mini_player.dart';
import 'package:custom_music_player/ui/widgets/now_playing_panel.dart';
import 'package:custom_music_player/ui/widgets/now_playing_sheet.dart';
import 'package:custom_music_player/ui/widgets/now_playing_view.dart';
import 'package:custom_music_player/ui/widgets/player/queue_list.dart';
import 'package:custom_music_player/ui/widgets/player/seek_bar.dart';
import 'package:custom_music_player/ui/widgets/player/transport_buttons.dart';
import 'package:custom_music_player/ui/widgets/player_bar.dart';
import 'package:custom_music_player/ui/widgets/track_row.dart';
import 'package:custom_music_player/ui/sleeve.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mewsic_tagfix/mewsic_tagfix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixture_library.dart';
import 'lyrics_test.dart' show FakeLrclib;
import 'player_test.dart' show FakeAudioBackend;

/// Drives the real UI against the fixture library on disk (see
/// `fixture_library.dart`), with only the audio engine faked out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final source = fixtureLibrary();
  if (source == null) {
    test('UI tests', () {}, skip: fixtureMissingReason);
    return;
  }

  late FakeAudioBackend audio;
  late PlayerModel player;
  late LibraryModel library;
  late SettingsStore settings;
  late FakeLrclib lrclib;

  /// What the folder picker hands back in a test; null is a cancelled pick.
  String? pickedFolder;

  /// Folder paths passed to reveal in a test.
  final revealedFolders = <String>[];

  /// What the Edit Info sheet asked to write, instead of touching the
  /// real files in the music folder.
  final written = <(File, TagEdit)>[];

  Widget buildApp() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: player),
        ChangeNotifierProvider(
          create: (_) => LibraryFolders(
            settings,
            source,
            library,
            pick: () async => pickedFolder,
            reveal: (path) async {
              revealedFolders.add(path);
              return true;
            },
          ),
        ),
        ChangeNotifierProvider(create: (_) => ThemeController(settings)),
        ChangeNotifierProvider(create: (_) => LyricsToggle(settings)),
        ChangeNotifierProvider(
          create: (_) => RecentAlbums(
            settings,
            player: player,
            current: () => player.currentTrack,
            albums: () => library.albums,
          ),
        ),
      ],
      child: Consumer<ThemeController>(
        builder: (context, theme, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: theme.mode,
          home: const AppShell(),
        ),
      ),
    );
  }

  /// Taps the sidebar or tab-bar entry for [label]: its labelled button
  /// where it has one, the icon rail's tooltip otherwise. (Home also has a
  /// "Songs" heading, which is not a button.)
  Future<void> openSection(WidgetTester tester, String label) async {
    final labelled = find.ancestor(
      of: find.text(label),
      matching: find.byType(InkWell),
    );
    await tester.tap(
      labelled.evaluate().isNotEmpty ? labelled.first : find.byTooltip(label),
    );
    await tester.pumpAndSettle();
  }

  /// The window must be wide enough for the sidebar + player bar layout.
  ///
  /// Scanning the music folders is real file I/O, and it has to run inside `runAsync`:
  /// a widget test drives a fake clock, against which a real I/O future would
  /// never complete.
  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1600, 1000),
    bool home = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      settings = await SettingsStore.open();
      audio = FakeAudioBackend();
      player = PlayerModel(settings, audio: audio);
      written.clear();
      revealedFolders.clear();
      source.activeRoots = null;
      source.added = const [];
      // Lyrics come from a script, never lrclib.net, and are not cached
      // anywhere that outlives the test.
      lrclib = FakeLrclib()
        ..answer = const LrclibRecord(
          synced: '[00:05.00]First line\n[00:12.00]Second line',
        );
      final support = await Directory.systemTemp.createTemp('lyrics');
      addTearDown(() => support.delete(recursive: true));
      LyricsStore.instance = LyricsStore(
        lrclib: lrclib,
        cacheRoot: () async => support,
      );
      library = LibraryModel(
        source,
        writeTags: (file, edit) async => written.add((file, edit)),
      );
      await library.load();
    });

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    // The app opens on Home; most tests are about the song list.
    if (!home) await openSection(tester, 'Songs');
  }

  testWidgets('All Songs lists every track with real tags', (tester) async {
    await pumpApp(tester);

    // The page has its own title, with the library totals under it.
    expect(
      find.descendant(
        of: find.byType(AllSongsPage),
        matching: find.text('Songs'),
      ),
      findsOneWidget,
    );
    expect(find.text('17 songs · 3 albums'), findsOneWidget);
    // Titles come from the m4a tags, not the filenames.
    expect(find.text('ABCD'), findsWidgets);
    expect(find.text('Magic (feat. JULIE)'), findsWidgets);
    expect(find.text('Can’t Slow Me, No'), findsWidgets);
  });

  testWidgets('sorting by artist reorders the list', (tester) async {
    await pumpApp(tester);

    library.setSort(SortField.artist, SortDirection.ascending);
    await tester.pumpAndSettle();
    expect(library.sortedTracks.first.artist, 'ITZY');

    library.setSort(SortField.artist, SortDirection.descending);
    await tester.pumpAndSettle();
    expect(library.sortedTracks.first.artist, 'YEJI');
  });

  testWidgets('field and direction are chosen from one menu', (tester) async {
    await pumpApp(tester);

    // The button shows the field; its arrow and tooltip carry the direction.
    expect(find.byTooltip('Sort: Title A-Z'), findsOneWidget);

    await tester.tap(find.byTooltip('Sort: Title A-Z'));
    await tester.pumpAndSettle();
    // All six combinations are offered.
    expect(find.text('Title  Z-A'), findsOneWidget);
    expect(find.text('Artist  A-Z'), findsOneWidget);
    expect(find.text('Album  Z-A'), findsOneWidget);

    await tester.tap(find.text('Artist  Z-A'));
    await tester.pumpAndSettle();

    expect(library.sortField, SortField.artist);
    expect(library.sortDirection, SortDirection.descending);
    expect(find.byTooltip('Sort: Artist Z-A'), findsOneWidget);
  });

  testWidgets('the phone header fits without scrolling or wrapping', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(400, 860));

    // The sort control used to sit behind a horizontal scroll, off-screen.
    expect(
      tester.getRect(find.byTooltip('Sort: Title A-Z')).right,
      lessThanOrEqualTo(400),
    );

    // And the action labels must stay on one line; when the sort menu shared
    // this row they wrapped to "Play / All" and "Shuffl / e".
    for (final label in ['Play all', 'Shuffle']) {
      expect(
        tester.getSize(find.text(label)).height,
        lessThan(24),
        reason: '"$label" wrapped onto a second line',
      );
      expect(tester.getRect(find.text(label)).right, lessThanOrEqualTo(400));
    }

    // The heading must not be ellipsised into "So...".
    final heading = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(AllSongsPage),
        matching: find.text('Songs'),
      ),
    );
    expect(
      heading.didExceedMaxLines,
      isFalse,
      reason: 'the "Songs" heading was truncated',
    );
  });

  testWidgets('every layout shows only one search box or search button', (
    tester,
  ) async {
    // Desktop wide: only the top CommandPrompt, no sidebar button or Songs filter.
    await pumpApp(tester, size: const Size(1280, 800));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CommandPrompt), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);

    // Tablet / medium: still only the single top CommandPrompt.
    await pumpApp(tester, size: const Size(850, 800));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CommandPrompt), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);

    // Phone: no inline TextField on Songs, only the single header search button.
    await pumpApp(tester, size: const Size(400, 860));
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
  });

  testWidgets('clicking a song plays that exact file', (tester) async {
    await pumpApp(tester);

    library.setSort(SortField.title, SortDirection.ascending);
    await tester.pumpAndSettle();

    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();

    expect(player.currentTrack?.title, 'ABCD');
    expect(audio.loadedPath, contains('ABCD'));
    expect(player.isPlaying, isTrue);
  });

  testWidgets('Albums shows both albums and opens a detail page', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Albums').first);
    await tester.pumpAndSettle();

    expect(find.text('3 albums · sorted by name'), findsOneWidget);
    expect(find.text('NA'), findsWidgets);
    expect(find.text('AIR - EP'), findsWidgets);

    await tester.tap(find.text('AIR - EP').first);
    await tester.pumpAndSettle();

    // Detail page: header, metadata line, and the two action buttons.
    expect(find.text('ALBUM'), findsOneWidget);
    expect(find.text('Play all'), findsOneWidget);
    expect(find.text('Shuffle'), findsOneWidget);
    expect(find.textContaining('YEJI'), findsWidgets);
    expect(find.textContaining('4 tracks'), findsOneWidget);
  });

  testWidgets('Play All queues the album in track order', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Albums').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AIR - EP').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play all'));
    await tester.pumpAndSettle();

    expect(player.shuffle, isFalse);
    expect(player.currentTrack?.title, 'Air');
    expect(player.queueInPlayOrder.map((t) => t.trackNumber), [1, 2, 3, 4]);
  });

  testWidgets('album Play next queues the album behind the current song', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Albums').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AIR - EP').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play next'));
    await tester.pumpAndSettle();

    final next = player.currentQueuePosition + 1;
    expect(player.currentTrack?.title, 'ABCD');
    expect(
      player.queueInPlayOrder.sublist(next, next + 4).map((t) => t.album),
      everyElement('AIR - EP'),
    );
  });

  testWidgets('album Shuffle plays the album with shuffle on', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Albums').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('NA').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shuffle'));
    await tester.pumpAndSettle();

    expect(player.shuffle, isTrue);
    expect(player.queueInPlayOrder.length, 7);
    expect(player.queueInPlayOrder.map((t) => t.album).toSet(), {'NA'});
  });

  testWidgets('the sidebar opens on Queue and switches cleanly with Lyrics', (
    tester,
  ) async {
    await pumpApp(tester);

    // Nothing to show yet, so the panel stays out of the way.
    expect(find.byType(NowPlayingPanel), findsNothing);

    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();

    Finder inPanel(Finder f) =>
        find.descendant(of: find.byType(NowPlayingPanel), matching: f);

    expect(find.byType(NowPlayingPanel), findsOneWidget);
    expect(inPanel(find.text('Queue')), findsOneWidget);
    expect(inPanel(find.byType(QueueList)), findsOneWidget);
    expect(inPanel(find.byType(AlbumArt)), findsNothing);
    expect(inPanel(find.byType(UpNextTabs)), findsNothing);
    expect(find.textContaining(RegExp(r'^\d+/17$')), findsOneWidget);
    // The player bar keeps the transport; the panel does not repeat it.
    expect(find.byTooltip('Next'), findsOneWidget);

    // Pressing the Lyrics button switches the sidebar straight to Lyrics.
    await tester.runAsync(
      () => LyricsStore.instance.forTrack(player.currentTrack!),
    );
    await tester.tap(find.byTooltip('Show lyrics'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(inPanel(find.text('Lyrics')), findsOneWidget);
    expect(inPanel(find.byType(LyricsView)), findsOneWidget);
    expect(inPanel(find.byType(QueueList)), findsNothing);
    expect(inPanel(find.byType(AlbumArt)), findsNothing);

    // Pressing Lyrics again closes the sidebar.
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar),
        matching: find.byTooltip('Hide lyrics'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingPanel), findsNothing);

    // Once closed it stays closed for the next track...
    await tester.tap(find.text('Air').first);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingPanel), findsNothing);

    // ...until Queue or Lyrics is asked for again.
    await tester.tap(find.byTooltip('Show queue'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingPanel), findsOneWidget);
    expect(inPanel(find.text('Queue')), findsOneWidget);

    // Clicking the playing song in the player bar opens the full-window player.
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar),
        matching: find.text('Air'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsOneWidget);
  });

  testWidgets('on a smaller window the sidebar docks only when asked', (
    tester,
  ) async {
    // Wide enough for the full sidebar, too narrow to auto-open the panel.
    await pumpApp(tester, size: const Size(1100, 800));

    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingPanel), findsNothing);

    await tester.tap(find.byTooltip('Show queue'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingPanel), findsOneWidget);

    // Docked, not overlaid: the panel ends at the window's outer padding
    // and the library is still clickable beside it.
    expect(tester.getRect(find.byType(NowPlayingPanel)).right, 1100 - 12);
    await tester.tap(find.text('Air').first);
    await tester.pumpAndSettle();
    expect(player.currentTrack?.title, 'Air');
    expect(find.byType(NowPlayingPanel), findsOneWidget);
  });

  testWidgets('Space toggles play and pause', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isFalse, reason: 'Space should pause');

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isTrue, reason: 'Space should resume');
  });

  testWidgets('transport buttons move through the queue', (tester) async {
    await pumpApp(tester);

    library.setSort(SortField.album, SortDirection.ascending);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Air').first);
    await tester.pumpAndSettle();
    expect(player.currentTrack?.title, 'Air');

    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(player.currentTrack?.title, 'Invasion');

    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(player.currentTrack?.title, 'Air');
  });

  testWidgets('shuffle and repeat buttons report their state', (tester) async {
    await pumpApp(tester);

    expect(find.byTooltip('Shuffle: off'), findsOneWidget);
    await tester.tap(find.byTooltip('Shuffle: off'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Shuffle: on'), findsOneWidget);

    // Repeat starts on "list" before anything is played.
    expect(find.byTooltip('Repeat: list'), findsOneWidget);
    await tester.tap(find.byTooltip('Repeat: list'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Repeat: one'), findsOneWidget);
    await tester.tap(find.byTooltip('Repeat: one'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Repeat: off'), findsOneWidget);
  });

  testWidgets('the theme switch offers Light, Dark and Auto', (
    tester,
  ) async {
    await pumpApp(tester);

    // Dark is the default.
    expect(settings.themeMode, 'dark');
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(settings.themeMode, 'light');
    expect(Theme.of(tester.element(find.byType(AllSongsPage))).brightness,
        Brightness.light);

    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(settings.themeMode, 'system');
  });

  testWidgets('the volume slider persists its value', (tester) async {
    await pumpApp(tester);

    await player.setVolume(0.33);
    await tester.pumpAndSettle();

    expect(find.text('33%'), findsOneWidget);
    expect(settings.volume, closeTo(0.33, 1e-9));
  });

  group('Home', () {
    testWidgets('is where the app opens, with the library at a glance', (
      tester,
    ) async {
      await pumpApp(tester, home: true);

      expect(find.byType(HomePage), findsOneWidget);
      expect(
        find.text(HomePage.greeting(DateTime.now())),
        findsOneWidget,
      );
      expect(
        find.textContaining('17 songs · 3 albums · '),
        findsOneWidget,
      );
      // Nothing played yet, so the shelf offers the albums themselves.
      expect(find.text('Your albums'), findsOneWidget);
      expect(find.text('Jump back in'), findsNothing);
      expect(find.text('AIR - EP'), findsWidgets);

      await tester.tap(find.text('See all 17'));
      await tester.pumpAndSettle();
      expect(find.byType(AllSongsPage), findsOneWidget);
    });

    testWidgets('Shuffle everything shuffles the whole library', (
      tester,
    ) async {
      await pumpApp(tester, home: true);

      await tester.tap(find.text('Shuffle everything'));
      await tester.pumpAndSettle();

      expect(player.shuffle, isTrue);
      expect(player.queueInPlayOrder.length, 17);
    });

    testWidgets('an album that plays comes first in Jump back in', (
      tester,
    ) async {
      await pumpApp(tester, home: true);

      await tester.tap(find.text('NA').first);
      await tester.pumpAndSettle();
      expect(find.byType(AlbumDetailPage), findsOneWidget);
      await tester.tap(find.text('Play all'));
      await tester.pumpAndSettle();

      await openSection(tester, 'Home');
      expect(find.text('Jump back in'), findsOneWidget);
      final first = tester.widget<AlbumCard>(find.byType(AlbumCard).first);
      expect(first.album.name, 'NA');
      expect(settings.recentAlbums.first, first.album.key);
    });

    testWidgets('fits a phone without overflowing', (tester) async {
      await pumpApp(tester, size: const Size(400, 860), home: true);

      expect(find.byType(HomePage), findsOneWidget);
      // The phone's pair of buttons, with the shorter label.
      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('Play all'), findsOneWidget);
      expect(find.byType(AlbumCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the full-window player opens from the bar and closes on Esc', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();

    // No button for it on desktop any more: the bar's song opens it.
    expect(find.byTooltip('Full-window player'), findsNothing);
    await tester.tap(
      find.descendant(of: find.byType(PlayerBar), matching: find.text('ABCD')),
    );
    // Halfway in, it is sliding up, not fading: a fade over its glass panel
    // flashes the window black on macOS.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.ancestor(
        of: find.byType(NowPlayingView),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(
      tester.getTopLeft(find.byType(NowPlayingView)).dy,
      greaterThan(0),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsOneWidget);
    expect(tester.getTopLeft(find.byType(NowPlayingView)).dy, 0);
    Finder inView(Finder f) =>
        find.descendant(of: find.byType(NowPlayingView), matching: f);
    expect(inView(find.text('ABCD')), findsWidgets);
    expect(inView(find.byType(QueueList)), findsOneWidget);
    expect(inView(find.byTooltip('Next')), findsOneWidget);
    // Media controls sit directly under the album and title without a glass box.
    expect(
      find.ancestor(
        of: inView(find.byType(SeekBar)),
        matching: inView(find.byType(Glass)),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: inView(find.byType(PlayPauseButton)),
        matching: inView(find.byType(Glass)),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);

    // Space still pauses while it is up.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsNothing);
  });

  testWidgets('folders can be added, muted, revealed, removed and restored', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(library.trackCount, 17);
    // The default folder itself can be removed too.
    expect(find.byTooltip('Remove from library'), findsOneWidget);

    // A folder outside the fixture library holding one more song.
    final extra = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('extra');
      final song = source.defaults.single
          .listSync(recursive: true)
          .whereType<File>()
          .firstWhere((f) => f.path.endsWith('.m4a'));
      await song.copy('${dir.path}/Bonus.m4a');
      return dir;
    });
    addTearDown(() => extra!.delete(recursive: true));
    pickedFolder = extra!.path;

    final folders = tester
        .element(find.byType(AppShell))
        .read<LibraryFolders>();
    await tester.runAsync(folders.add);
    await tester.pumpAndSettle();
    expect(library.trackCount, 18);
    expect(find.byTooltip('Remove from library'), findsNWidgets(2));

    // Open Manage Folders dialog from the sidebar.
    await tester.tap(find.byTooltip('Manage folders'));
    await tester.pumpAndSettle();
    expect(find.byType(ManageFoldersDialog), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);

    // Reveal the first folder.
    await tester.tap(find.byIcon(Icons.folder_open_rounded).first);
    await tester.pumpAndSettle();
    expect(revealedFolders, [source.defaults.single.path]);

    // Mute the added folder via its switch: library drops back to 17 songs.
    await tester.runAsync(() => folders.setEnabled(extra.path, false));
    await tester.pumpAndSettle();
    expect(library.trackCount, 17);
    expect(find.textContaining('Muted ·'), findsOneWidget);

    // Remove the default folder, then restore it from the dialog.
    await tester.runAsync(() => folders.remove(source.defaults.single.path));
    await tester.pumpAndSettle();
    expect(library.trackCount, 0);
    expect(find.text('Restore'), findsOneWidget);

    await tester.runAsync(
      () => folders.restoreDefault(source.defaults.single.path),
    );
    await tester.pumpAndSettle();
    expect(library.trackCount, 17);

    // Remove the added folder.
    await tester.runAsync(() => folders.remove(extra.path));
    await tester.pumpAndSettle();
    expect(library.trackCount, 17);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(ManageFoldersDialog), findsNothing);
    expect(find.byTooltip('Remove from library'), findsOneWidget);
  });

  testWidgets('queue hides played history above the currently playing track', (
    tester,
  ) async {
    await pumpApp(tester);

    // Play the 3rd track of AIR - EP (tracks: Air, Invasion, Can't Slow Me No, 258).
    await openSection(tester, 'Albums');
    await tester.tap(find.text('AIR - EP').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play all'));
    await tester.pumpAndSettle();

    // Advance twice so tracks 0 and 1 are now in history.
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();

    final played0 = player.queueInPlayOrder[0].title;
    final played1 = player.queueInPlayOrder[1].title;
    final current = player.queueInPlayOrder[2].title;
    final upcoming = player.queueInPlayOrder[3].title;

    Finder inQueue(Finder f) =>
        find.descendant(of: find.byType(QueueList), matching: f);

    expect(inQueue(find.text(played0)), findsNothing);
    expect(inQueue(find.text(played1)), findsNothing);
    expect(inQueue(find.text(current)), findsOneWidget);
    expect(inQueue(find.text(upcoming)), findsOneWidget);

    // The currently playing song is at the very top of the queue list.
    final currentRow = tester.widget<QueueRow>(
      find.descendant(
        of: find.byType(QueueList),
        matching: find.byType(QueueRow),
      ).first,
    );
    expect(currentRow.title, current);
    expect(currentRow.isCurrent, isTrue);
  });

  group('Artists', () {
    testWidgets('lists the artists and opens one', (tester) async {
      await pumpApp(tester);

      await openSection(tester, 'Artists');
      expect(find.byType(ArtistsPage), findsOneWidget);
      expect(find.text('YEJI'), findsWidgets);
      expect(find.text('NAYEON'), findsWidgets);

      await tester.tap(find.text('YEJI').first);
      await tester.pumpAndSettle();
      expect(find.byType(ArtistDetailPage), findsOneWidget);
      expect(find.text('ARTIST'), findsOneWidget);
      expect(find.text('AIR - EP'), findsWidgets);

      await tester.tap(find.text('Play all'));
      await tester.pumpAndSettle();
      expect(player.currentTrack?.artist, 'YEJI');
      expect(player.queueInPlayOrder.map((t) => t.album).toSet(), {
        'AIR - EP',
      });
    });

    testWidgets('Go to artist from a song opens its artist', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go to artist'));
      await tester.pumpAndSettle();

      expect(find.byType(ArtistDetailPage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ArtistDetailPage),
          matching: find.text('ITZY'),
        ),
        // The heading, and the artist line on each of their album cards.
        findsWidgets,
      );
    });

    testWidgets('fits a phone without overflowing', (tester) async {
      await pumpApp(tester, size: const Size(400, 860));

      await openSection(tester, 'Artists');
      expect(find.byType(ArtistsPage), findsOneWidget);
      await tester.tap(find.text('NAYEON').first);
      await tester.pumpAndSettle();
      expect(find.byType(ArtistDetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Play Next', () {
    testWidgets('from the album page queues the track behind the current one',
        (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Albums').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('AIR - EP').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play all'));
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'Air');

      // Right-click the album's last track.
      final last = player.queueInPlayOrder.last.title;
      await tester.tap(find.text(last).first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      // The menu's entry, not the album's own Play next button.
      final menuPlayNext = find.widgetWithText(
        PopupMenuItem<TrackAction>,
        'Play next',
      );
      expect(menuPlayNext, findsOneWidget);
      expect(find.text('Edit info…'), findsOneWidget);

      await tester.tap(menuPlayNext);
      await tester.pumpAndSettle();

      expect(player.queueInPlayOrder[1].title, last);
      expect(player.pendingPlayNextCount, 1);
      expect(player.currentTrack?.title, 'Air');
      expect(find.text('Playing next: $last'), findsOneWidget);
    });
  });

  testWidgets('Add to queue from a row puts the song last', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('ABCD').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();

    expect(player.currentTrack?.title, 'ABCD');
    expect(player.queueInPlayOrder.last.title, 'CAKE');
    expect(find.text('Added to queue: CAKE'), findsOneWidget);
  });

  group('Edit Info', () {
    testWidgets('right-clicking a row opens the editor pre-filled', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('Edit info…'), findsOneWidget);

      await tester.tap(find.text('Edit info…'));
      await tester.pumpAndSettle();

      expect(find.byType(EditTrackInfoDialog), findsOneWidget);
      expect(find.widgetWithText(TextField, 'CAKE'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'ITZY'), findsNWidgets(2));
      expect(find.widgetWithText(TextField, 'KILL MY DOUBT - EP'), findsOneWidget);
      expect(find.text('02 CAKE.m4a'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(EditTrackInfoDialog), findsNothing);
      expect(written, isEmpty);
    });

    testWidgets('saving writes the file and updates the list and albums', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.longPress(find.text('CAKE').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit info…'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'CAKE'), 'Cake');
      await tester.enterText(
          find.widgetWithText(TextField, 'KILL MY DOUBT - EP'), 'Kill My Doubt');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(EditTrackInfoDialog), findsNothing);
      expect(written.length, 1);
      expect(written.single.$1.path, endsWith('02 CAKE.m4a'));
      expect(written.single.$2.title, 'Cake');
      expect(written.single.$2.album, 'Kill My Doubt');
      expect(written.single.$2.artist, 'ITZY');
      expect(written.single.$2.trackNumber, 2);

      // The row reflects the edit without a rescan...
      expect(find.text('Cake'), findsWidgets);
      expect(find.text('Kill My Doubt'), findsWidgets);
      expect(find.textContaining('Saved to'), findsOneWidget);
      // ...and the albums regrouped around the new name.
      final names = library.albums.map((a) => a.name).toList();
      expect(names, contains('Kill My Doubt'));
      expect(Album.group(library.sortedTracks).length, 4);
    });

    testWidgets('a write failure is shown in the sheet, not swallowed', (
      tester,
    ) async {
      await pumpApp(tester);
      library = LibraryModel(
        library.source,
        writeTags: (_, _) async =>
            throw const TagWriteException('disk says no'),
      );
      await tester.runAsync(library.load);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit info…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(EditTrackInfoDialog), findsOneWidget);
      expect(find.text('disk says no'), findsOneWidget);
      expect(find.text('CAKE'), findsWidgets);
    });

    testWidgets('an unexpected error still hands the sheet back', (
      tester,
    ) async {
      await pumpApp(tester);
      library = LibraryModel(
        library.source,
        writeTags: (_, _) async => throw RangeError('bad atom'),
      );
      await tester.runAsync(library.load);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit info…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('bad atom'), findsOneWidget);
      // Not stuck: Cancel works again.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(EditTrackInfoDialog), findsNothing);
    });

    testWidgets('the playing track is renamed in the player bar too', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.tap(find.text('CAKE').first);
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'CAKE');

      await tester.tap(find.text('CAKE').first, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit info…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'CAKE'), 'Cake');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(player.currentTrack?.title, 'Cake');
      expect(find.text('CAKE'), findsNothing);
    });
  });

  group('medium (portrait tablet) layout', () {
    // A 10-inch tablet held upright: past the phone breakpoint, but with no
    // room for the labelled sidebar and a docked panel.
    const tablet = Size(800, 1200);

    testWidgets('collapses the sidebar to an icon rail', (tester) async {
      await pumpApp(tester, size: tablet);

      expect(find.byType(PlayerBar), findsOneWidget);
      // Labels live in tooltips now; "Albums" is not drawn anywhere.
      expect(find.text('Albums'), findsNothing);
      expect(find.byTooltip('Albums'), findsOneWidget);
      expect(find.text('Light'), findsNothing);
      expect(find.byTooltip('Theme: Dark'), findsOneWidget);
      // One button cycles through the three.
      await tester.tap(find.byTooltip('Theme: Dark'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Theme: Auto'), findsOneWidget);

      // Folder management stays accessible from the compact icon rail.
      expect(find.byTooltip('Manage folders'), findsOneWidget);
      await tester.tap(find.byTooltip('Manage folders'));
      await tester.pumpAndSettle();
      expect(find.byType(ManageFoldersDialog), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Albums'));
      await tester.pumpAndSettle();
      expect(find.text('3 albums · sorted by name'), findsOneWidget);
    });

    testWidgets('Now Playing slides over the library and dismisses on tap', (
      tester,
    ) async {
      await pumpApp(tester, size: tablet);

      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();
      // Parked off-screen until asked for.
      expect(
        tester.getRect(find.byType(NowPlayingPanel)).left,
        greaterThanOrEqualTo(800),
      );

      await tester.tap(find.byTooltip('Show queue'));
      await tester.pumpAndSettle();
      // Open, it lines up with the window's outer padding.
      expect(tester.getRect(find.byType(NowPlayingPanel)).right, 800 - 12);
      expect(find.text('Queue'), findsOneWidget);

      // Tapping the dimmed library closes the panel instead of hitting a song.
      await tester.tapAt(const Offset(150, 400));
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'ABCD');
      expect(
        tester.getRect(find.byType(NowPlayingPanel)).left,
        greaterThanOrEqualTo(800),
      );
    });
  });

  group('compact (phone) layout', () {
    // A typical phone in logical pixels; well under the 700 breakpoint.
    const phone = Size(400, 860);

    testWidgets('uses bottom navigation and a mini player, without overflow', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);

      // Two tabs in a floating capsule stand in for a Material navigation
      // bar ("Songs" is also the page title).
      expect(find.text('Songs'), findsNWidgets(2));
      expect(find.text('Albums'), findsOneWidget);
      expect(find.byType(MiniPlayer), findsOneWidget);
      // The desktop chrome must be gone.
      expect(find.byType(PlayerBar), findsNothing);
      // The totals sit under the heading rather than beside it, so the
      // heading is not truncated.
      expect(find.text('17 songs · 3 albums'), findsOneWidget);
      expect(find.text('ABCD'), findsWidgets);
    });

    testWidgets('the album column is dropped on a narrow screen', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);

      // No table heading at all on a phone; rows are two-line entries.
      expect(find.textContaining('TITLE'), findsNothing);
      expect(find.text('ALBUM'), findsNothing);
      expect(find.text('ARTIST'), findsNothing);
      // Artist and album move under the title instead of vanishing.
      expect(find.text('NAYEON · NA'), findsWidgets);
      expect(find.text('YEJI · AIR - EP'), findsWidgets);
    });

    testWidgets('a tap anywhere on a row plays it, not just on its text', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);

      // A finger never hovers, so the row used to accept taps only on the
      // text itself; the blank space right of the time did nothing.
      final row = tester.getRect(
        find.ancestor(
          of: find.text('ABCD').first,
          matching: find.byType(TrackRow),
        ),
      );
      await tester.tapAt(Offset(row.right - 4, row.center.dy));
      await tester.pumpAndSettle();

      expect(player.currentTrack?.title, 'ABCD');
    });

    testWidgets('tapping a song then the mini player opens the full player', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);

      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'ABCD');

      await tester.tap(find.byType(MiniPlayer));
      await tester.pumpAndSettle();

      // Every control the desktop bar has must be reachable here. The mini
      // player carries its own Next/Pause, so scope to the sheet.
      expect(find.byType(NowPlayingSheet), findsOneWidget);
      Finder inSheet(Finder f) =>
          find.descendant(of: find.byType(NowPlayingSheet), matching: f);

      expect(inSheet(find.byTooltip('Next')), findsOneWidget);
      expect(inSheet(find.byTooltip('Previous')), findsOneWidget);
      expect(inSheet(find.byTooltip('Shuffle: off')), findsOneWidget);
      expect(inSheet(find.byTooltip('Repeat: list')), findsOneWidget);
      expect(inSheet(find.text('Up next')), findsOneWidget);
    });

    testWidgets('the A–Z rail jumps down the song list', (tester) async {
      await pumpApp(tester, size: phone);

      final rail = find.byType(AlphabetRail);
      expect(rail, findsOneWidget);
      double offset() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      expect(offset(), 0);

      // The last letter shown is the furthest down the list.
      final letters = find.descendant(of: rail, matching: find.byType(Text));
      await tester.tap(letters.last);
      await tester.pumpAndSettle();
      expect(offset(), greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('navigating to Albums works from the bottom bar', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);

      await tester.tap(find.text('Albums').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlbumsPage),
          matching: find.text('Albums'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('AIR - EP').first);
      await tester.pumpAndSettle();
      expect(find.text('Play all'), findsOneWidget);

      await tester.tap(find.text('Play all'));
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'Air');
    });

    testWidgets('last song clears the mini player even with system nav inset', (
      tester,
    ) async {
      // Simulate an Android phone with a 48px bottom navigation bar.
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      await pumpApp(tester, size: phone);

      // Scroll All Songs to the very bottom.
      final listScrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(AllSongsPage),
          matching: find.byType(Scrollable),
        ),
      );
      listScrollable.position.jumpTo(listScrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();

      final lastTitle = library.sortedTracks.last.title;
      final lastRow = find.ancestor(
        of: find.text(lastTitle).last,
        matching: find.byType(TrackRow),
      );
      final miniTop = tester.getRect(find.byType(MiniPlayer)).top;
      expect(
        tester.getRect(lastRow).bottom,
        lessThanOrEqualTo(miniTop),
        reason: 'Last song in All Songs must scroll completely above MiniPlayer',
      );
      // And tapping the last song actually plays it instead of hitting MiniPlayer.
      await tester.tap(lastRow);
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, lastTitle);

      // Same check on AlbumDetailPage (NA has 7 tracks).
      await openSection(tester, 'Albums');
      await tester.tap(find.text('NA').first);
      await tester.pumpAndSettle();
      final albumScrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(AlbumDetailPage),
          matching: find.byType(Scrollable),
        ),
      );
      albumScrollable.position.jumpTo(albumScrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();

      final album = library.albums.firstWhere((a) => a.name == 'NA');
      final lastAlbumTrack = album.tracks.last.title;
      final lastAlbumRow = find.ancestor(
        of: find.text(lastAlbumTrack).last,
        matching: find.byType(TrackRow),
      );
      expect(
        tester.getRect(lastAlbumRow).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(MiniPlayer)).top),
        reason: 'Last song in AlbumDetailPage must scroll above MiniPlayer',
      );
    });
  });
  group('lyrics', () {
    Finder inSheet(Finder f) =>
        find.descendant(of: find.byType(NowPlayingSheet), matching: f);
    Finder inPanel(Finder f) =>
        find.descendant(of: find.byType(NowPlayingPanel), matching: f);

    /// Finding lyrics reads the song file, a chain of real I/O that the
    /// test's fake clock would stall partway through. So they are loaded
    /// under `runAsync` first; the view then picks up the finished result,
    /// whose callback also runs on the real event loop.
    Future<void> showLyrics(WidgetTester tester) async {
      await tester.runAsync(
        () => LyricsStore.instance.forTrack(player.currentTrack!),
      );
      await tester.tap(find.text('Lyrics'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('the phone sheet swaps the queue for timed lyrics', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 860));
      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(MiniPlayer));
      await tester.pumpAndSettle();
      expect(inSheet(find.byType(QueueList)), findsOneWidget);

      await showLyrics(tester);

      // The cover stays; the queue makes way.
      expect(inSheet(find.byType(AlbumArt)), findsOneWidget);
      expect(inSheet(find.byType(QueueList)), findsNothing);
      expect(find.text('First line'), findsOneWidget);
      expect(find.text('Lyrics from lrclib.net'), findsOneWidget);
      // The queue position belongs to the queue.
      expect(inSheet(find.text('4/17')), findsNothing);
      expect(tester.takeException(), isNull);

      // A line is a way to jump to that point in the song.
      await tester.ensureVisible(find.text('Second line'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second line'));
      await tester.pump();
      expect(audio.position, const Duration(seconds: 12));

      // The choice outlives the sheet and the app.
      expect(settings.showLyrics, isTrue);
      await tester.ensureVisible(find.text('Up next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Up next'));
      await tester.pumpAndSettle();
      expect(find.text('First line'), findsNothing);
      expect(inSheet(find.byType(QueueList)), findsOneWidget);
      expect(settings.showLyrics, isFalse);
    });

    testWidgets('the docked panel shows only lyrics when toggled from the bar', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('CAKE').first);
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingPanel), findsOneWidget);

      lrclib.answer = null;
      await tester.runAsync(
        () => LyricsStore.instance.forTrack(player.currentTrack!),
      );
      await tester.tap(find.byTooltip('Show lyrics'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(inPanel(find.byType(AlbumArt)), findsNothing);
      expect(inPanel(find.byType(LyricsView)), findsOneWidget);
      expect(find.text('No lyrics found'), findsOneWidget);
      expect(lrclib.lookups, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an unreachable lrclib.net says so, and a tap asks again', (
      tester,
    ) async {
      const unreachable = "Couldn't reach lrclib.net\nTap to try again";
      await pumpApp(tester);
      await tester.tap(find.text('CAKE').first);
      await tester.pumpAndSettle();

      lrclib.unavailable = true;
      await tester.runAsync(
        () => LyricsStore.instance.forTrack(player.currentTrack!),
      );
      await tester.tap(find.byTooltip('Show lyrics'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text(unreachable), findsOneWidget);
      expect(find.text('No lyrics found'), findsNothing);

      // The tap's lookup, made ahead under `runAsync` like above.
      lrclib.unavailable = false;
      await tester.runAsync(
        () => LyricsStore.instance.forTrack(player.currentTrack!, retry: true),
      );
      await tester.tap(find.text(unreachable));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.text('First line'), findsOneWidget);
      expect(lrclib.lookups, 2);
    });

    testWidgets('a short window shows lyrics in the panel without overflowing', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(1400, 640));
      // Few rows fit this short a window; pick one near the top.
      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();

      await tester.runAsync(
        () => LyricsStore.instance.forTrack(player.currentTrack!),
      );
      await tester.tap(find.byTooltip('Show lyrics'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(inPanel(find.byType(LyricsView)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('command prompt', () {
    Finder prompt() => find.descendant(
      of: find.byType(CommandPrompt),
      matching: find.byType(TextField),
    );
    bool promptFocused(WidgetTester tester) =>
        tester.widget<TextField>(prompt()).focusNode!.hasFocus;

    testWidgets('is focused on launch and plays an album on Enter', (
      tester,
    ) async {
      await pumpApp(tester, home: true);
      expect(promptFocused(tester), isTrue);

      await tester.enterText(prompt(), 'kill my doubt');
      await tester.pumpAndSettle();
      expect(find.byType(CommandResults), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(player.isPlaying, isTrue);
      expect(player.queueInPlayOrder.length, 6);
      expect(
        player.queueInPlayOrder.map((t) => t.album).toSet(),
        {'KILL MY DOUBT - EP'},
      );

      // Done: the prompt clears and lets go, so Space is play/pause again.
      expect(find.byType(CommandResults), findsNothing);
      expect(promptFocused(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(player.isPlaying, isFalse);
    });

    testWidgets('shuffle <artist> plays all of theirs shuffled', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.enterText(prompt(), 'kew shuffle nayeon');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(player.shuffle, isTrue);
      expect(player.queueInPlayOrder.length, 7);
      expect(player.queueInPlayOrder.map((t) => t.album).toSet(), {'NA'});
    });

    testWidgets('next <song> queues it behind the current track', (
      tester,
    ) async {
      await pumpApp(tester);
      library.setSort(SortField.title, SortDirection.ascending);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Air').first);
      await tester.pumpAndSettle();
      // Clicking the list let go of the prompt; / takes it back.
      expect(promptFocused(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(promptFocused(tester), isTrue);

      await tester.enterText(prompt(), 'next cake');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(player.currentTrack?.title, 'Air');
      expect(
        player.queueInPlayOrder[player.currentQueuePosition + 1].title,
        'CAKE',
      );
      expect(find.text('Playing next: CAKE'), findsOneWidget);
    });

    testWidgets('Space is play/pause while empty and a space once typing', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(player.isPlaying, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(player.isPlaying, isFalse);

      await tester.enterText(prompt(), 'kill');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(player.isPlaying, isFalse, reason: 'Space was typed, not run');
    });

    testWidgets('arrows pick another match and Escape backs out', (
      tester,
    ) async {
      await pumpApp(tester);

      // Down goes to the second result as shown: the best match first,
      // then the rest grouped by kind.
      await tester.enterText(prompt(), 'air');
      await tester.pumpAndSettle();
      final shown = CommandResults.visible(
        searchLibrary('air', library.albums, limit: 8),
        null,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final second = shown[1];
      expect(
        player.currentTrack,
        second.tracks[second.kind == MatchKind.song ? second.startIndex : 0],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.enterText(prompt(), 'nayeon');
      await tester.pumpAndSettle();
      expect(find.byType(CommandResults), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(prompt()).controller!.text, isEmpty);
      expect(find.byType(CommandResults), findsNothing);
      expect(promptFocused(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(promptFocused(tester), isFalse);
    });

    testWidgets('a kind chip narrows the results to that kind', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.enterText(prompt(), 'air');
      await tester.pumpAndSettle();
      expect(find.text('Top result'.toUpperCase()), findsOneWidget);
      await tester.tap(find.text('Albums · 1'));
      await tester.pumpAndSettle();
      // The prompt keeps the keyboard, so Enter plays the one album.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'Air');
      expect(player.queueInPlayOrder.length, 4);
    });

    testWidgets('the top result plays next from its own button', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('ABCD').first);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.enterText(prompt(), 'cake');
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommandResults),
          matching: find.text('Play next'),
        ),
      );
      await tester.pumpAndSettle();
      expect(player.currentTrack?.title, 'ABCD');
      expect(
        player.queueInPlayOrder[player.currentQueuePosition + 1].title,
        'CAKE',
      );
    });

    testWidgets('on a phone the search button opens it as a sheet', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 860));
      expect(find.byType(CommandPrompt), findsNothing);

      await tester.tap(find.byTooltip('Play by name'));
      await tester.pumpAndSettle();
      expect(find.byType(CommandSheet), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byType(CommandSheet),
          matching: find.byType(TextField),
        ),
        'kill my doubt',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommandSheet),
          matching: find.textContaining('Album ·'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CommandSheet), findsNothing);
      expect(player.queueInPlayOrder.length, 6);
      expect(player.isPlaying, isTrue);
    });
  });

  group('mewsic:// links', () {
    testWidgets('an album link opens that album\'s page', (tester) async {
      await pumpApp(tester);
      expect(find.byType(AlbumDetailPage), findsNothing);

      AppLinks.instance.receive(
        'mewsic://album?name=KILL%20MY%20DOUBT%20-%20EP',
      );
      await tester.pumpAndSettle();

      final page = tester.widget<AlbumDetailPage>(
        find.byType(AlbumDetailPage),
      );
      expect(page.album.name, 'KILL MY DOUBT - EP');
    });

    testWidgets('a play link plays the album and leaves the page alone', (
      tester,
    ) async {
      await pumpApp(tester);

      AppLinks.instance.receive(
        'mewsic://album?name=KILL%20MY%20DOUBT%20-%20EP&action=play',
      );
      await tester.pumpAndSettle();

      expect(player.isPlaying, isTrue);
      expect(player.queueInPlayOrder.map((t) => t.album).toSet(), {
        'KILL MY DOUBT - EP',
      });
      expect(player.queueInPlayOrder.first.trackNumber, 1);
      expect(find.byType(AlbumDetailPage), findsNothing);
    });

    testWidgets('a shuffle link shuffles the album', (tester) async {
      await pumpApp(tester);

      AppLinks.instance.receive(
        'mewsic://album?name=KILL%20MY%20DOUBT%20-%20EP&action=shuffle',
      );
      await tester.pumpAndSettle();

      expect(player.isPlaying, isTrue);
      expect(player.shuffle, isTrue);
      expect(player.queueInPlayOrder, hasLength(6));
    });

    testWidgets('a song link plays from that song, its album after it', (
      tester,
    ) async {
      await pumpApp(tester);
      final album = library.albums.firstWhere(
        (a) => a.name == 'KILL MY DOUBT - EP',
      );
      final third = album.tracks[2];

      final path = Uri.encodeQueryComponent(third.path);
      AppLinks.instance.receive('mewsic://song?path=$path');
      await tester.pumpAndSettle();

      expect(player.currentTrack, third);
      expect(player.queueInPlayOrder, album.tracks);
    });

    testWidgets('control links drive the player', (tester) async {
      await pumpApp(tester);
      Future<void> send(String what) async {
        AppLinks.instance.receive('mewsic://control?do=$what');
        await tester.pumpAndSettle();
      }

      await send('shuffle-all');
      expect(player.isPlaying, isTrue);
      expect(player.shuffle, isTrue);
      expect(player.queueInPlayOrder, hasLength(library.trackCount));

      final first = player.currentTrack;
      await send('next');
      expect(player.currentTrack, isNot(first));

      await send('play-pause');
      expect(player.isPlaying, isFalse);
      await send('play-pause');
      expect(player.isPlaying, isTrue);

      await send('shuffle');
      expect(player.shuffle, isFalse);
    });

    testWidgets('a control link\'s id is reported once it has played', (
      tester,
    ) async {
      await pumpApp(tester);
      AppLinks.instance.handled.value = null;

      AppLinks.instance.receive('mewsic://control?do=shuffle-all&id=k3x9');
      await tester.pumpAndSettle();

      expect(AppLinks.instance.handled.value, 'k3x9');
      expect(player.isPlaying, isTrue);
      expect(player.currentTrack, isNotNull);
    });

    testWidgets('an album no longer in the library says so', (tester) async {
      await pumpApp(tester);

      AppLinks.instance.receive('mewsic://album?name=Gone');
      await tester.pumpAndSettle();

      expect(find.byType(AlbumDetailPage), findsNothing);
      expect(find.text('No album called "Gone" any more'), findsOneWidget);
    });

    testWidgets('a search link types into the prompt', (tester) async {
      await pumpApp(tester);

      AppLinks.instance.receive('mewsic://search?q=kill%20my%20doubt');
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byType(CommandPrompt),
          matching: find.byType(TextField),
        ),
      );
      expect(field.controller!.text, 'kill my doubt');
      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.byType(CommandResults), findsOneWidget);
    });

    testWidgets('on a narrow window a search link opens the sheet', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 860));

      AppLinks.instance.receive('mewsic://search?q=nayeon');
      await tester.pumpAndSettle();

      expect(find.byType(CommandSheet), findsOneWidget);
      expect(find.text('nayeon'), findsOneWidget);
    });
  });
}
