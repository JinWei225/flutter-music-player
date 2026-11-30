import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/library/command_search.dart';
import '../../core/library/library_model.dart';
import '../../core/player/player_model.dart';
import '../sleeve.dart';
import '../theme.dart';
import 'album_art.dart';
import 'sleeve_widgets.dart';

// A kew-style prompt: type an artist, album or song and press Enter to play
// it. `shuffle <query>` plays the match shuffled and `next <query>` queues it
// behind the current track; a leading `kew` is accepted out of habit.

/// Desktop matches shown at once; the phone sheet scrolls through more.
const int _kDesktopResults = 8;
const int _kPhoneResults = 30;

(ParsedCommand, List<CommandMatch>) _search(
  BuildContext context,
  String text,
  int limit,
) {
  final command = ParsedCommand.parse(text);
  final albums = context.watch<LibraryModel>().albums;
  return (command, searchLibrary(command.query, albums, limit: limit));
}

/// Plays [match] as [verb] asks.
void runCommand(BuildContext context, CommandVerb verb, CommandMatch match) {
  final player = context.read<PlayerModel>();
  switch (verb) {
    case CommandVerb.play:
      player.playTracks(
        match.tracks,
        startIndex: match.startIndex,
        shuffle: false,
      );
    case CommandVerb.shuffle:
      player.playTracks(match.tracks, shuffle: true);
    case CommandVerb.next:
      // A song queues just itself; an album or artist all of its tracks,
      // in order, behind whatever is playing.
      final tracks = match.kind == MatchKind.song
          ? [match.tracks[match.startIndex]]
          : match.tracks;
      if (!player.hasTrack) {
        player.playTracks(tracks, shuffle: false);
        return;
      }
      for (final t in tracks) {
        player.playNext(t);
      }
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Playing next: ${match.label}'),
            duration: const Duration(seconds: 2),
          ),
        );
  }
}

/// A field with no box of its own: it sits inside the glass search pill.
/// The theme's outlined, filled inputs would otherwise apply, since a
/// collapsed decoration only clears the base border.
InputDecoration _bare(String hint, SleeveColors s) => InputDecoration(
  isCollapsed: true,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  hintText: hint,
  hintStyle: sleeveBody(14, color: s.dim),
);

/// What Enter does with the modifiers held: Shift shuffles, Cmd (Ctrl
/// off a Mac) queues next, plain Enter does what the typed verb says.
CommandVerb _verbForEnter(CommandVerb typed) {
  final keys = HardwareKeyboard.instance;
  if (keys.isShiftPressed) return CommandVerb.shuffle;
  if (keys.isMetaPressed || keys.isControlPressed) return CommandVerb.next;
  return typed;
}

/// The modifier key that queues next, as the hints spell it.
String get _nextKey =>
    defaultTargetPlatform == TargetPlatform.macOS ? '⌘↵' : 'Ctrl ↵';

String _verbLabel(CommandVerb verb) => switch (verb) {
  CommandVerb.play => 'play',
  CommandVerb.shuffle => 'shuffle',
  CommandVerb.next => 'play next',
};

/// The play-by-name field in the desktop search pill, with matches in a
/// glass dropdown underneath while it has text. [focusNode] belongs to the shell,
/// which focuses it on launch and on `/`, and [onFinished] hands focus back
/// to the shell once a command has run or the prompt is dismissed.
class CommandPrompt extends StatefulWidget {
  final FocusNode focusNode;
  final VoidCallback onFinished;

  /// What is typed into the prompt. The shell owns it so a `mewsic://search`
  /// link can fill it in; the prompt clears it after each command.
  final TextEditingController controller;

  const CommandPrompt({
    super.key,
    required this.focusNode,
    required this.onFinished,
    required this.controller,
  });

  @override
  State<CommandPrompt> createState() => _CommandPromptState();
}

class _CommandPromptState extends State<CommandPrompt> {
  TextEditingController get _controller => widget.controller;
  final _overlay = OverlayPortalController();
  final _link = LayerLink();
  int _selected = 0;

  /// Narrows the matches to one kind, from the chips over them.
  MatchKind? _filter;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_sync);
    _controller.addListener(_onText);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_sync);
    _controller.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    _selected = 0;
    _sync();
  }

  /// Shows the dropdown while the prompt is focused and has a query.
  void _sync() {
    final show =
        widget.focusNode.hasFocus &&
        ParsedCommand.parse(_controller.text).query.isNotEmpty;
    if (show) {
      _overlay.show();
    } else {
      _overlay.hide();
    }
    setState(() {});
  }

  void _finish() {
    _controller.clear();
    widget.focusNode.unfocus();
    widget.onFinished();
  }

  void _run(CommandVerb verb, CommandMatch match) {
    runCommand(context, verb, match);
    _finish();
  }

  KeyEventResult _onKey(
    FocusNode node,
    KeyEvent event,
    ParsedCommand command,
    List<CommandMatch> matches,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    // With nothing typed, Space still means play/pause: opening the app and
    // pressing Space resumes the music, as it did before the prompt existed.
    if (key == LogicalKeyboardKey.space && _controller.text.isEmpty) {
      context.read<PlayerModel>().togglePlayPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_controller.text.isEmpty) {
        _finish();
      } else {
        _controller.clear();
      }
      return KeyEventResult.handled;
    }
    if (matches.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % matches.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected = (_selected - 1 + matches.length) % matches.length,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _run(
        _verbForEnter(command.verb),
        matches[_selected.clamp(0, matches.length - 1)],
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final (command, found) = _search(
      context,
      _controller.text,
      _kDesktopResults,
    );
    final matches = CommandResults.visible(found, _filter);
    final focused = widget.focusNode.hasFocus;

    return OverlayPortal(
      controller: _overlay,
      overlayChildBuilder: (context) {
        final width = (MediaQuery.sizeOf(context).width * 0.5).clamp(
          360.0,
          640.0,
        );
        return Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(-16, 18),
            // Taps on the results are not "outside" the prompt.
            child: TextFieldTapRegion(
              child: SizedBox(
                width: width,
                child: CommandResults(
                  command: command,
                  matches: found,
                  filter: _filter,
                  onFilter: (f) => setState(() {
                    _filter = f;
                    _selected = 0;
                  }),
                  selected: _selected,
                  onPick: (m) => _run(command.verb, m),
                  onRun: _run,
                  showKeys: true,
                ),
              ),
            ),
          ),
        );
      },
      child: CompositedTransformTarget(
        link: _link,
        child: Focus(
          // Sees keys before the field and the app-wide text shortcuts, so
          // the arrows move the selection rather than the caret.
          onKeyEvent: (node, event) => _onKey(node, event, command, matches),
          canRequestFocus: false,
          skipTraversal: true,
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 20,
                color: focused ? s.mew : s.dim,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: widget.focusNode,
                  onTapOutside: (_) {
                    if (widget.focusNode.hasFocus) _finish();
                  },
                  style: sleeveBody(14, color: s.text),
                  cursorColor: s.mew,
                  cursorWidth: 2,
                  decoration: _bare(
                    focused
                        ? 'Artist, album or song  ·  shuffle …  ·  next …'
                        : 'Search your library and play by name',
                    s,
                  ),
                ),
              ),
              // The shortcut means nothing on a touch screen.
              if (!focused &&
                  _controller.text.isEmpty &&
                  defaultTargetPlatform != TargetPlatform.android &&
                  defaultTargetPlatform != TargetPlatform.iOS) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: s.hover,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    defaultTargetPlatform == TargetPlatform.macOS
                        ? '⌘K'
                        : 'Ctrl K',
                    style: sleeveBody(12, color: s.dim),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The phone's prompt: a full-height sheet with the field on top, opened
/// from the search button. There is no hardware keyboard to "just start
/// typing", so it is a deliberate tap away instead of always focused.
class CommandSheet extends StatefulWidget {
  /// Typed in already when the sheet opens, as a `mewsic://search` link asks.
  final String initialQuery;

  const CommandSheet({super.key, this.initialQuery = ''});

  static Future<void> show(BuildContext context, {String query = ''}) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => CommandSheet(initialQuery: query),
      );

  @override
  State<CommandSheet> createState() => _CommandSheetState();
}

class _CommandSheetState extends State<CommandSheet> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  MatchKind? _filter;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run(CommandVerb verb, CommandMatch match) {
    // Run against the sheet's parent context: the sheet is about to close.
    final navigator = Navigator.of(context);
    runCommand(context, verb, match);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final (command, found) = _search(context, _controller.text, _kPhoneResults);
    final matches = CommandResults.visible(found, _filter);

    return Material(
      color: s.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: s.hover,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: s.line),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, size: 20, color: s.mew),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                autofocus: true,
                                textInputAction: TextInputAction.go,
                                autocorrect: false,
                                enableSuggestions: false,
                                style: sleeveBody(16, color: s.text),
                                cursorColor: s.mew,
                                onSubmitted: (_) {
                                  if (matches.isNotEmpty) {
                                    _run(command.verb, matches.first);
                                  }
                                },
                                decoration: _bare('Artist, album or song', s),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Close',
                      child: Material(
                        color: s.hover,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 26,
                              color: s.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: command.query.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: Text(
                          'Type to play an artist, album or song. Start with '
                          '"shuffle" to shuffle it, or "next" to queue it '
                          'after the current song.',
                          style: sleeveBody(14, color: s.dim),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: CommandResults(
                          command: command,
                          matches: found,
                          filter: _filter,
                          onFilter: (f) => setState(() => _filter = f),
                          selected: 0,
                          onPick: (m) => _run(command.verb, m),
                          onRun: _run,
                          rowHeight: 60,
                          boxed: false,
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

/// The match list shared by the desktop dropdown and the phone sheet: chips
/// to narrow it to one kind, the best match as a card with its own play
/// buttons, then the rest grouped into songs, albums and artists.
class CommandResults extends StatelessWidget {
  final ParsedCommand command;

  /// Every match, before [filter]; the chips count these.
  final List<CommandMatch> matches;
  final MatchKind? filter;
  final ValueChanged<MatchKind?> onFilter;

  /// Index into [visible] of the match Enter would run.
  final int selected;

  /// A row or the card was tapped: run it as the typed verb says.
  final ValueChanged<CommandMatch> onPick;

  /// One of the card's buttons was pressed.
  final void Function(CommandVerb verb, CommandMatch match) onRun;
  final double rowHeight;

  /// Draws the frosted panel of the desktop dropdown.
  final bool boxed;

  /// Adds the line of keyboard hints.
  final bool showKeys;

  const CommandResults({
    super.key,
    required this.command,
    required this.matches,
    required this.filter,
    required this.onFilter,
    required this.selected,
    required this.onPick,
    required this.onRun,
    this.rowHeight = 56,
    this.boxed = true,
    this.showKeys = false,
  });

  /// The order the results are shown, and arrowed through, in: the best
  /// match first, then the others grouped by kind, each group in rank order.
  static List<CommandMatch> visible(
    List<CommandMatch> matches,
    MatchKind? filter,
  ) {
    final kept = filter == null
        ? matches
        : [
            for (final m in matches)
              if (m.kind == filter) m,
          ];
    if (kept.isEmpty) return kept;
    return [
      kept.first,
      for (final kind in _groupOrder)
        for (final m in kept.skip(1))
          if (m.kind == kind) m,
    ];
  }

  static const _groupOrder = [
    MatchKind.song,
    MatchKind.album,
    MatchKind.artist,
  ];

  static String _groupName(MatchKind kind) => switch (kind) {
    MatchKind.song => 'Songs',
    MatchKind.album => 'Albums',
    MatchKind.artist => 'Artists',
  };

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final shown = visible(matches, filter);
    Widget key(String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: s.hover,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: s.line),
      ),
      child: Text(label, style: sleeveBody(11, color: s.text)),
    );
    Widget hint(String k, String action) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        key(k),
        const SizedBox(width: 6),
        Text(action, style: sleeveBody(12, color: s.dim)),
      ],
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
      child: Text(text.toUpperCase(), style: sectionLabelStyle(context)),
    );

    final rows = <Widget>[
      _FilterChips(matches: matches, filter: filter, onFilter: onFilter),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Text(
            'No match for "${command.query}"',
            style: sleeveBody(14, color: s.dim),
          ),
        )
      else ...[
        label('Top result'),
        _TopResult(
          match: shown.first,
          selected: selected == 0,
          onTap: () => onPick(shown.first),
          onRun: (verb) => onRun(verb, shown.first),
        ),
        for (var i = 1; i < shown.length; i++) ...[
          if (shown[i].kind != shown[i - 1].kind || i == 1)
            label(_groupName(shown[i].kind)),
          _ResultRow(
            match: shown[i],
            selected: i == selected,
            height: rowHeight,
            verb: _verbLabel(command.verb),
            onTap: () => onPick(shown[i]),
          ),
        ],
      ],
      if (showKeys)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: s.line)),
          ),
          child: Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              hint('↑↓', 'move'),
              hint('↵', _verbLabel(command.verb)),
              hint('⇧↵', 'shuffle'),
              hint(_nextKey, 'play next'),
              hint('esc', 'close'),
            ],
          ),
        ),
    ];

    final list = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
    if (!boxed) return Material(type: MaterialType.transparency, child: list);
    return Glass(
      borderRadius: BorderRadius.circular(24),
      tint: s.surface.withValues(alpha: 0.86),
      padding: const EdgeInsets.all(8),
      child: Material(type: MaterialType.transparency, child: list),
    );
  }
}

/// All / Songs / Albums / Artists, each with how many matches it holds.
class _FilterChips extends StatelessWidget {
  final List<CommandMatch> matches;
  final MatchKind? filter;
  final ValueChanged<MatchKind?> onFilter;

  const _FilterChips({
    required this.matches,
    required this.filter,
    required this.onFilter,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    Widget chip(String label, MatchKind? kind) {
      final on = filter == kind;
      return Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? s.text : s.hover,
          shape: StadiumBorder(
            side: on ? BorderSide.none : BorderSide(color: s.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onFilter(kind),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Text(
                label,
                style: sleeveBody(
                  13,
                  weight: on ? FontWeight.w600 : FontWeight.w500,
                  color: on ? s.ink : s.soft,
                ),
              ),
            ),
          ),
        ),
      );
    }

    int count(MatchKind kind) => matches.where((m) => m.kind == kind).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          chip('All', null),
          for (final kind in CommandResults._groupOrder)
            if (count(kind) > 0)
              chip('${CommandResults._groupName(kind)} · ${count(kind)}', kind),
        ],
      ),
    );
  }
}

/// The best match, larger, with Play, Shuffle and Play next of its own.
class _TopResult extends StatelessWidget {
  final CommandMatch match;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<CommandVerb> onRun;

  const _TopResult({
    required this.match,
    required this.selected,
    required this.onTap,
    required this.onRun,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final cover = match.tracks.isEmpty
        ? null
        : match.tracks[match.kind == MatchKind.song ? match.startIndex : 0];

    Widget button(String label, CommandVerb verb, {bool primary = false}) =>
        PillButton(
          label: label,
          primary: primary,
          icon: switch (verb) {
            CommandVerb.play => Icons.play_arrow_rounded,
            CommandVerb.shuffle => Icons.shuffle_rounded,
            CommandVerb.next => Icons.playlist_play_rounded,
          },
          onPressed: () => onRun(verb),
        );

    return Material(
      color: selected ? s.text.withValues(alpha: 0.1) : s.hover,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AlbumArt(
                    size: 64,
                    track: cover,
                    radius: 14,
                    circle: match.kind == MatchKind.artist,
                  ),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          match.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sleeveDisplay(
                            20,
                            weight: FontWeight.w700,
                            color: s.text,
                          ),
                        ),
                        Text(
                          _describe(match),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sleeveBody(13, color: s.dim),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  button('Play', CommandVerb.play, primary: true),
                  button('Shuffle', CommandVerb.shuffle),
                  button('Play next', CommandVerb.next),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Song · YEJI · AIR - EP", "Album · ITZY · 6 songs", "Artist · …".
String _describe(CommandMatch match) {
  final count = match.tracks.length;
  String songs(int n) => '$n ${n == 1 ? 'song' : 'songs'}';
  switch (match.kind) {
    case MatchKind.artist:
      final albums = {for (final t in match.tracks) t.albumKey}.length;
      return 'Artist · ${albums == 1 ? '1 album' : '$albums albums'} · '
          '${songs(count)}';
    case MatchKind.album:
      return 'Album · ${match.album!.artist} · ${songs(count)}';
    case MatchKind.song:
      final t = match.tracks[match.startIndex];
      return 'Song · ${t.artist} · ${t.album}';
  }
}

class _ResultRow extends StatelessWidget {
  final CommandMatch match;
  final bool selected;
  final double height;
  final String verb;
  final VoidCallback onTap;

  const _ResultRow({
    required this.match,
    required this.selected,
    required this.height,
    required this.verb,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final time = match.kind == MatchKind.song
        ? match.tracks[match.startIndex].duration
        : match.totalDuration;
    final cover = match.tracks.isEmpty
        ? null
        : match.tracks[match.kind == MatchKind.song ? match.startIndex : 0];

    return Material(
      color: selected ? s.text.withValues(alpha: 0.1) : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              AlbumArt(
                size: 40,
                track: cover,
                radius: 10,
                circle: match.kind == MatchKind.artist,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      match.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sleeveBody(
                        14,
                        weight: FontWeight.w600,
                        color: s.text,
                      ),
                    ),
                    Text(
                      _describe(match),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sleeveBody(12, color: s.dim),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (selected)
                Text(
                  '↵ $verb',
                  style: sleeveBody(12, weight: FontWeight.w600, color: s.mew),
                )
              else
                Text(formatDuration(time), style: sleeveBody(12, color: s.dim)),
            ],
          ),
        ),
      ),
    );
  }
}
