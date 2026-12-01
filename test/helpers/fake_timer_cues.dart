import 'package:coffee_diary/core/platform/timer_cues.dart';

/// A [TimerCues] that records the calls instead of using the channel.
class FakeTimerCues extends TimerCues {
  /// Creates an empty recorder.
  FakeTimerCues();

  /// Every `play` that reached the channel, in order.
  final List<({TimerCue cue, bool vibrate, bool sound})> plays = [];

  /// Number of `prepare` calls.
  int prepares = 0;

  /// Number of `release` calls.
  int releases = 0;

  @override
  Future<void> prepare() async => prepares++;

  @override
  Future<void> play(
    TimerCue cue, {
    required bool vibrate,
    required bool sound,
  }) async {
    if (!vibrate && !sound) return;
    plays.add((cue: cue, vibrate: vibrate, sound: sound));
  }

  @override
  Future<void> release() async => releases++;
}
