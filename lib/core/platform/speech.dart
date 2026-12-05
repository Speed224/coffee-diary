import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the phone can speak the app language offline (ADR-0056).
enum SpeechStatus {
  /// An offline voice for the language is selected.
  ready,

  /// The engine works but has no offline voice for the language.
  noVoice,

  /// No text-to-speech engine, or it failed to start.
  unavailable,
}

/// On-device text-to-speech, best effort (ADR-0056).
abstract interface class Speech {
  /// Picks an offline voice for [languageCode] ('en', 'it').
  Future<SpeechStatus> prepare(String languageCode);

  /// Speaks [text] now, dropping anything still queued.
  Future<void> speak(String text);

  /// Stops speaking.
  Future<void> stop();

  /// Frees the engine; [speak] then needs a new [prepare].
  Future<void> release();

  /// Opens the system text-to-speech settings; false when the platform has
  /// none.
  Future<bool> openSettings();
}

/// [Speech] over `coffee_diary/speech` (ADR-0056).
///
/// A missing handler (tests, unsupported platform) or a native failure is
/// swallowed: the coach is an extra, the timer works without it.
class ChannelSpeech implements Speech {
  /// Creates the service; [channel] is injectable for tests.
  const ChannelSpeech({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/speech',
  );

  /// The channel used.
  final MethodChannel channel;

  @override
  Future<SpeechStatus> prepare(String languageCode) async {
    final answer = await _invoke<String>('prepare', {'language': languageCode});
    return switch (answer) {
      'ready' => SpeechStatus.ready,
      'noVoice' => SpeechStatus.noVoice,
      _ => SpeechStatus.unavailable,
    };
  }

  @override
  Future<void> speak(String text) => _invoke<void>('speak', {'text': text});

  @override
  Future<void> stop() => _invoke<void>('stop');

  @override
  Future<void> release() => _invoke<void>('release');

  @override
  Future<bool> openSettings() async =>
      await _invoke<bool>('openSettings') ?? false;

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The text-to-speech service; tests override it with a recording fake.
final speechProvider = Provider<Speech>((ref) => const ChannelSpeech());
