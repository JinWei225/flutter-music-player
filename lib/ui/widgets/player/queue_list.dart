import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/player/player_model.dart';
import '../../sleeve.dart';
import '../../theme.dart';
import '../sleeve_widgets.dart';
import '../track_row.dart' show showTrackMenu, TrackAction;

/// The queue in playback order, so it reflects shuffle. Tapping a row jumps
/// to it; right-click or long-press offers "Play Next", which pulls the row
/// up behind the current track.
class QueueList extends StatelessWidget {
  /// Size to the content instead of scrolling, for use inside another scroll
  /// view.
  final bool shrinkWrap;
  final double horizontalPadding;
  final EdgeInsets padding;

  /// 44 on a phone, where each row is a tap target.
  final double rowMinHeight;

  const QueueList({
    super.key,
    this.shrinkWrap = false,
    this.horizontalPadding = 16,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
    this.rowMinHeight = 0,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerModel>();
    final tracks = player.queueInPlayOrder;
    final current = player.currentQueuePosition;
    // Start from the currently playing track so previously played history stays
    // hidden above it.
    final start = tracks.isEmpty ? 0 : current.clamp(0, tracks.length - 1);
    final visibleCount = tracks.length - start;

    return ListView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      itemCount: visibleCount,
      itemBuilder: (context, i) {
        final queueIndex = start + i;
        final t = tracks[queueIndex];
        return QueueRow(
          index: queueIndex,
          title: t.title,
          artist: t.artist,
          duration: t.duration,
          isCurrent: queueIndex == current,
          isPast: false,
          horizontalPadding: horizontalPadding,
          minHeight: rowMinHeight,
          onTap: () => player.playQueuePosition(queueIndex),
          onPlayNext: queueIndex == current ? null : () => player.playNext(t),
        );
      },
    );
  }
}

/// One queue entry: number, title over artist, and length. The playing
/// entry is marked with the playing bars on a soft accent ground, like the
/// library lists.
class QueueRow extends StatelessWidget {
  final int index;
  final String title;
  final String artist;
  final Duration? duration;
  final bool isCurrent;
  final bool isPast;
  final double horizontalPadding;
  final double minHeight;
  final VoidCallback onTap;

  /// Null for the row that is playing: it is already "next" as far as the
  /// queue is concerned, so the menu is left out.
  final VoidCallback? onPlayNext;

  const QueueRow({
    super.key,
    required this.index,
    required this.title,
    required this.artist,
    required this.duration,
    required this.isCurrent,
    required this.isPast,
    required this.onTap,
    this.onPlayNext,
    this.horizontalPadding = 16,
    this.minHeight = 0,
  });

  Future<void> _showMenu(BuildContext context, Offset at) async {
    final choice = await showTrackMenu(context, at);
    if (choice == TrackAction.playNext) onPlayNext?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);

    // Already-played entries recede so the upcoming queue reads first.
    final fade = isPast ? 0.55 : 1.0;
    // The playing entry is marked by its bars and ground; its title stays
    // white, since the album's light accent on a ground tinted with that
    // same accent reads poorly.
    final titleColor = s.text.withValues(alpha: fade);
    final mutedColor = s.dim.withValues(alpha: fade);

    return GestureDetector(
      onSecondaryTapUp: onPlayNext == null
          ? null
          : (d) => _showMenu(context, d.globalPosition),
      onLongPressStart: onPlayNext == null
          ? null
          : (d) => _showMenu(context, d.globalPosition),
      child: Material(
        color: isCurrent ? s.mewSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: math.max(minHeight, 52)),
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 6,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: isCurrent
                      ? const Align(
                          alignment: Alignment.centerLeft,
                          child: PlayingBars(height: 12),
                        )
                      : Text(
                          '${index + 1}',
                          style: sleeveBody(
                            12,
                            color: s.faint.withValues(alpha: fade),
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sleeveBody(
                          14,
                          weight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sleeveBody(12, color: mutedColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatDuration(duration),
                  style: sleeveBody(12, color: mutedColor).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
