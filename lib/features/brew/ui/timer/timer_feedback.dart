import 'package:flutter/services.dart';

import '../../../../core/platform/keep_awake.dart';
import '../../../../core/settings/app_settings.dart';
import 'brew_timer.dart';

/// Haptics, click sound and keep-awake for timer events (ADR-0014).
///
/// Settings are read at each event, so a change applies to the next tap.
class TimerFeedback {
  /// Creates the feedback; [settings] reads the current settings.
  TimerFeedback(this._settings, this._keepAwake);

  final AppSettings Function() _settings;
  final KeepAwake _keepAwake;

  /// Gives feedback for an accepted timer [event].
  Future<void> on(TimerEvent event) async {
    final s = _settings();
    // Keep-awake first: a haptic or sound failure must not skip it, and a
    // stop releases the lock whatever the setting says.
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
    if (s.timerHaptics) {
      switch (event) {
        case TimerEvent.started:
        case TimerEvent.stopped:
        case TimerEvent.resumed:
          await HapticFeedback.heavyImpact();
        case TimerEvent.bloomEnded:
        case TimerEvent.poured:
          await HapticFeedback.mediumImpact();
      }
    }
    if (s.timerSound) await SystemSound.play(SystemSoundType.click);
  }

  /// Releases the wake lock (screen disposed or times cleared).
  Future<void> release() => _keepAwake.set(false);
}
