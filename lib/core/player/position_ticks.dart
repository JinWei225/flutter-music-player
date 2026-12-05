import 'dart:async';

/// [source] thinned out for progress lines and times: at most one position
/// per [every], the newest one, except that a jump of more than [jump] from
/// the last position passed on (a seek, or the next track starting) goes
/// through at once, so the line never snaps back after a drag.
///
/// The player's own stream can report the position on every playback
/// event, many times a second, and each report repaints the window, every
/// glass panel included. A seek bar moves less than a pixel in a quarter
/// of a second, so a quarter of a second apart looks the same and lets the
/// window sit still in between.
///
/// Each listener gets its own pacing. The last position seen is always
/// passed on in the end, so a paused bar settles on the right spot.
Stream<Duration> throttlePosition(
  Stream<Duration> source, {
  Duration every = const Duration(milliseconds: 250),
  Duration jump = const Duration(seconds: 1),
}) {
  late StreamController<Duration> out;
  StreamSubscription<Duration>? input;
  Timer? gate;
  Duration? pending;
  Duration? last;

  void emit(Duration position) {
    out.add(position);
    last = position;
    pending = null;
    gate?.cancel();
    gate = Timer(every, () {
      gate = null;
      final waiting = pending;
      if (waiting != null) emit(waiting);
    });
  }

  void onPosition(Duration position) {
    final previous = last;
    if (gate == null ||
        (previous != null && (position - previous).abs() > jump)) {
      emit(position);
    } else {
      pending = position;
    }
  }

  out = StreamController<Duration>(
    onListen: () {
      input = source.listen(
        onPosition,
        onError: out.addError,
        onDone: () {
          final waiting = pending;
          if (waiting != null) out.add(waiting);
          gate?.cancel();
          out.close();
        },
      );
    },
    onPause: () => input?.pause(),
    onResume: () => input?.resume(),
    onCancel: () {
      gate?.cancel();
      return input?.cancel();
    },
  );
  return out.stream;
}
