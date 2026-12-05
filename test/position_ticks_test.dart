import 'dart:async';

import 'package:custom_music_player/core/player/position_ticks.dart';
import 'package:flutter_test/flutter_test.dart';

Duration ms(int n) => Duration(milliseconds: n);

void main() {
  // testWidgets for its fake clock: pump moves the timers on.
  testWidgets('passes on at most one position per period, the newest', (
    tester,
  ) async {
    final source = StreamController<Duration>();
    final seen = <Duration>[];
    final sub = throttlePosition(source.stream).listen(seen.add);

    source.add(ms(0)); // the first goes through at once
    await tester.pump();
    expect(seen, [ms(0)]);

    for (var t = 16; t < 250; t += 16) {
      source.add(ms(t));
      await tester.pump(ms(16));
    }
    expect(seen, [ms(0)], reason: 'held within the period');

    await tester.pump(ms(30));
    expect(seen, [ms(0), ms(240)], reason: 'the newest, once it is over');

    unawaited(sub.cancel());
    unawaited(source.close());
  });

  testWidgets('a seek goes through at once', (tester) async {
    final source = StreamController<Duration>();
    final seen = <Duration>[];
    final sub = throttlePosition(source.stream).listen(seen.add);

    source.add(ms(10000));
    await tester.pump(ms(20));
    source.add(ms(10020)); // ordinary progress: held
    source.add(ms(95000)); // dragged far ahead: shown straight away
    await tester.pump(ms(20));
    expect(seen, [ms(10000), ms(95000)]);

    await tester.pump(ms(300));
    expect(seen, [ms(10000), ms(95000)], reason: 'nothing newer to pass on');

    unawaited(sub.cancel());
    unawaited(source.close());
  });

  testWidgets('settles on the last position when updates stop', (
    tester,
  ) async {
    final source = StreamController<Duration>();
    final seen = <Duration>[];
    final sub = throttlePosition(source.stream).listen(seen.add);

    source.add(ms(0));
    await tester.pump(ms(100));
    source.add(ms(100)); // then paused: no more reports
    await tester.pump(ms(400));
    expect(seen.last, ms(100));

    unawaited(sub.cancel());
    unawaited(source.close());
  });
}
