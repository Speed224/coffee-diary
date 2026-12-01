import '../../../../core/platform/keep_awake.dart';
import '../../../../core/platform/timer_cues.dart';
import '../../../../core/settings/app_settings.dart';
import 'brew_timer.dart';

/// Vibration, sound and keep-awake for timer events (ADR-0014, ADR-0034).
///
/// Settings are read at each event, so a change applies to the next tap.
class TimerFeedback {
  /// Creates the feedback; [settings] reads the current settings.
  TimerFeedback(this._settings, this._keepAwake, this._cues);

  final AppSettings Function() _settings;
  final KeepAwake _keepAwake;
  final TimerCues _cues;

  /// Gives feedback for an accepted timer [event].
  Future<void> on(TimerEvent event) async {
    final s = _settings();
    // Keep-awake first: a cue failure must not skip it, and a stop releases
    // the lock whatever the setting says.
    switch (event) {
      case TimerEvent.started:
      case TimerEvent.resumed:
        if (s.timerKeepAwake) await _keepAwake.set(true);
      case TimerEvent.stopped:
        await _keepAwake.set(false);
      case TimerEvent.bloomEnded:
      case TimerEvent.poured:
        break;
    }
    final cue = switch (event) {
      TimerEvent.started ||
      TimerEvent.stopped ||
      TimerEvent.resumed => TimerCue.edge,
      TimerEvent.bloomEnded || TimerEvent.poured => TimerCue.mark,
    };
    await _cues.play(cue, vibrate: s.timerHaptics, sound: s.timerSound);
  }

  /// Prepares the cues (screen opened).
  Future<void> prepare() => _cues.prepare();

  /// Releases the wake lock and the cues (screen disposed or times cleared).
  Future<void> release() async {
    await _keepAwake.set(false);
    await _cues.release();
  }
}
