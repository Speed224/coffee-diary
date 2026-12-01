import 'package:coffee_diary/core/platform/timer_cues.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/timer/timer_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_keep_awake.dart';
import '../../../helpers/fake_timer_cues.dart';

void main() {
  late FakeKeepAwake awake;
  late FakeTimerCues cues;

  setUp(() {
    awake = FakeKeepAwake();
    cues = FakeTimerCues();
  });

  TimerFeedback feedback(AppSettings s) => TimerFeedback(() => s, awake, cues);

  test('edge for start, stop and resume; mark for bloom and pour', () async {
    final f = feedback(const AppSettings());
    for (final e in TimerEvent.values) {
      await f.on(e);
    }
    expect(cues.plays.map((p) => p.cue), [
      for (final e in TimerEvent.values)
        switch (e) {
          TimerEvent.started ||
          TimerEvent.stopped ||
          TimerEvent.resumed => TimerCue.edge,
          TimerEvent.bloomEnded || TimerEvent.poured => TimerCue.mark,
        },
    ]);
    expect(cues.plays.every((p) => p.vibrate && p.sound), isTrue);
  });

  test('settings are read at each event and passed through', () async {
    var s = const AppSettings(timerSound: false, timerHaptics: false);
    final f = TimerFeedback(() => s, awake, cues);
    await f.on(TimerEvent.poured);
    expect(cues.plays, isEmpty);
    s = const AppSettings(timerHaptics: false);
    await f.on(TimerEvent.poured);
    expect(cues.plays.single, (
      cue: TimerCue.mark,
      vibrate: false,
      sound: true,
    ));
    s = const AppSettings(timerSound: false);
    await f.on(TimerEvent.started);
    expect(cues.plays.last, (cue: TimerCue.edge, vibrate: true, sound: false));
  });

  test('every setting off: no cue, stop still releases keep-awake', () async {
    final f = feedback(
      const AppSettings(
        timerHaptics: false,
        timerSound: false,
        timerKeepAwake: false,
      ),
    );
    await f.on(TimerEvent.started);
    await f.on(TimerEvent.stopped);
    expect(cues.plays, isEmpty);
    expect(awake.calls, [false]);
  });
}
