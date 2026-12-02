import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which timer cue to play: edge = start/stop/resume, mark = end of bloom/pour.
enum TimerCue {
  /// Start, pause and resume.
  edge,

  /// Start or end of a pour, end of the bloom, undo.
  mark,
}

/// Timer vibration and sound over `coffee_diary/timer_cues` (ADR-0034).
///
/// Best effort: a missing handler (tests, unsupported platform) or a native
/// failure is swallowed, because the timer works without it.
class TimerCues {
  /// Creates the service; [channel] is injectable for tests.
  const TimerCues({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/timer_cues',
  );

  /// The channel used.
  final MethodChannel channel;

  /// Loads the sounds and prepares the haptics (brew screen opened).
  Future<void> prepare() => _invoke('prepare');

  /// Plays [cue]; no call when both [vibrate] and [sound] are false.
  Future<void> play(
    TimerCue cue, {
    required bool vibrate,
    required bool sound,
  }) {
    if (!vibrate && !sound) return Future.value();
    return _invoke('play', {
      'cue': cue.name,
      'vibrate': vibrate,
      'sound': sound,
    });
  }

  /// Frees the native resources (brew screen disposed).
  Future<void> release() => _invoke('release');

  Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // Best effort.
    } on MissingPluginException {
      // No native handler on this platform.
    }
  }
}

/// The timer cues service; tests override it with a recording fake.
final timerCuesProvider = Provider<TimerCues>((ref) => const TimerCues());
