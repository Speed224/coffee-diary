import 'package:coffee_diary/core/platform/speech.dart';

/// A [Speech] that records the calls instead of using the channel.
class FakeSpeech implements Speech {
  /// Creates a recorder whose [prepare] answers [status].
  FakeSpeech([this.status = SpeechStatus.ready]);

  /// The answer of [prepare].
  SpeechStatus status;

  /// The languages [prepare] was asked for.
  final List<String> prepares = [];

  /// Every text spoken, in order.
  final List<String> spoken = [];

  /// Number of [stop] calls.
  int stops = 0;

  /// Number of [release] calls.
  int releases = 0;

  /// Number of [openSettings] calls.
  int settingsOpened = 0;

  @override
  Future<SpeechStatus> prepare(String languageCode) async {
    prepares.add(languageCode);
    return status;
  }

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> release() async => releases++;

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}
