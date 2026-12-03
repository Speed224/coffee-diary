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

  /// Gives feedback for a timer [event] (a tap, or a guided step due or
  /// soon: light cue ahead, strong cue at the start); [running] is whether the
  /// timer runs after it (an undo can start or pause it).
  Future<void> on(TimerEvent event, {required bool running}) async {
    final s = _settings();
    // Keep-awake first: a cue failure must not skip it, and a pause releases
    // the lock whatever the setting says.
    switch (event) {
      case TimerEvent.started:
      case TimerEvent.resumed:
        if (s.timerKeepAwake) await _keepAwake.set(true);
      case TimerEvent.paused:
      case TimerEvent.reset:
        await _keepAwake.set(false);
      case TimerEvent.undone:
        await _keepAwake.set(running && s.timerKeepAwake);
      case TimerEvent.pourStarted:
      case TimerEvent.pourEnded:
      case TimerEvent.bloomEnded:
      case TimerEvent.stepSoon:
      case TimerEvent.stepDue:
      case TimerEvent.stepSkipped:
        break;
    }
    // Reset is quiet: it follows a confirm dialog.
    final cue = switch (event) {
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
    };
    if (cue == null) return;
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
