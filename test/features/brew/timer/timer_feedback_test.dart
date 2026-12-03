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

  test('edge for start, pause and resume; mark for pours, bloom and undo; '
      'reset is quiet', () async {
    final f = feedback(const AppSettings());
    for (final e in TimerEvent.values) {
      await f.on(e, running: false);
    }
    expect(cues.plays.map((p) => p.cue), [
      for (final e in TimerEvent.values)
        ?switch (e) {
          TimerEvent.started ||
          TimerEvent.paused ||
          TimerEvent.resumed ||
          TimerEvent.stepDue => TimerCue.edge,
          TimerEvent.pourStarted ||
          TimerEvent.pourEnded ||
          TimerEvent.bloomEnded ||
          TimerEvent.stepSoon ||
          TimerEvent.stepSkipped ||
          TimerEvent.undone => TimerCue.mark,
          TimerEvent.reset => null,
        },
    ]);
    expect(cues.plays.every((p) => p.vibrate && p.sound), isTrue);
  });

  test('settings are read at each event and passed through', () async {
    var s = const AppSettings(timerSound: false, timerHaptics: false);
    final f = TimerFeedback(() => s, awake, cues);
    await f.on(TimerEvent.pourStarted, running: true);
    expect(cues.plays, isEmpty);
    s = const AppSettings(timerHaptics: false);
    await f.on(TimerEvent.pourStarted, running: true);
    expect(cues.plays.single, (
      cue: TimerCue.mark,
      vibrate: false,
      sound: true,
    ));
    s = const AppSettings(timerSound: false);
    await f.on(TimerEvent.started, running: true);
    expect(cues.plays.last, (cue: TimerCue.edge, vibrate: true, sound: false));
  });

  test('every setting off: no cue, pause still releases keep-awake', () async {
    final f = feedback(
      const AppSettings(
        timerHaptics: false,
        timerSound: false,
        timerKeepAwake: false,
      ),
    );
    await f.on(TimerEvent.started, running: true);
    await f.on(TimerEvent.paused, running: false);
    expect(cues.plays, isEmpty);
    expect(awake.calls, [false]);
  });
}
