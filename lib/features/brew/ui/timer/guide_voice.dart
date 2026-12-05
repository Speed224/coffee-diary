import 'dart:async';

import '../../../../core/brew/guide_speech.dart';
import '../../../../core/brew/guide_text.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/platform/speech.dart';
import '../../../../core/settings/app_settings.dart';
import 'brew_timer.dart';

/// The voice coach of a guided run (ADR-0056, spec r19 §3.4): reads each step
/// aloud [stepLead] before it starts, once.
///
/// It has no ticker: the brew form calls [update] on every timer event (the
/// timer's own lead cues and step events), which is when a step can become
/// due. Settings are read at each call, so the switch applies to the next
/// step. Steps that pass while the voice is off are skipped silently.
class GuideVoice {
  /// Creates the coach; [l10n] gives the app language's strings at the time.
  GuideVoice({
    required this.speech,
    required this.settings,
    required this.l10n,
    this.onLost,
  });

  /// The text-to-speech service.
  final Speech speech;

  /// Reads the current settings.
  final AppSettings Function() settings;

  /// The strings of the app language at the time of the call.
  final AppLocalizations Function() l10n;

  /// Called once when the voice turns out not to be usable (it disappeared
  /// after it was switched on); the coach then stays silent.
  final void Function(SpeechStatus status)? onLost;

  int _announced = 0;
  SpeechStatus? _status;
  bool _told = false;

  /// Steps of the plan already read (or passed with the voice off).
  int get announced => _announced;

  /// Follows [timer]: idle starts over, paused is quiet, running reads the
  /// steps that are due.
  Future<void> update(BrewTimer timer) async {
    final on = settings().guideVoice;
    switch (timer.status) {
      case TimerStatus.idle:
        _announced = 0;
        if (on) await speech.stop();
        return;
      case TimerStatus.paused:
        if (on) await speech.stop();
        return;
      case TimerStatus.running:
        break;
    }
    // Read before any await: the form may be gone by the time speech is ready.
    final strings = l10n();
    final g = timer.guide;
    if (g == null) return;
    final next = guideAnnouncements(
      g,
      elapsedMs: timer.elapsed().inMilliseconds,
      shiftMs: timer.guideShiftMs,
      announced: _announced,
    );
    if (next.steps.isEmpty) return;
    _announced = next.announced;
    if (!on || !await _ready()) return;
    // A pause or a reset while the engine got ready: stay quiet.
    if (timer.status != TimerStatus.running) return;
    final grams = guideSpokenGrams(strings);
    await speech.speak(
      [
        for (final s in next.steps)
          guideStepInstruction(strings, s, grams: grams, spoken: true),
      ].join('. '),
    );
  }

  Future<bool> _ready() async {
    _status ??= await speech.prepare(l10n().localeName);
    final status = _status!;
    if (status != SpeechStatus.ready && !_told) {
      _told = true;
      onLost?.call(status);
    }
    return status == SpeechStatus.ready;
  }

  /// Forgets what the engine said (the switch was turned on again, perhaps
  /// after a voice was installed).
  void forget() {
    _status = null;
    _told = false;
  }

  /// Stops speaking.
  Future<void> stop() => speech.stop();

  /// Frees the engine (screen left).
  Future<void> release() {
    _status = null;
    return speech.release();
  }
}
