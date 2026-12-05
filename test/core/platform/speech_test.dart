import 'package:coffee_diary/core/platform/speech.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// ChannelSpeech swallows a missing handler and native failures (ADR-0056).

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = ChannelSpeech.defaultChannel;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('no handler: unavailable, nothing throws', () async {
    messenger.setMockMethodCallHandler(channel, null);
    const speech = ChannelSpeech();
    expect(await speech.prepare('en'), SpeechStatus.unavailable);
    expect(await speech.openSettings(), isFalse);
    await speech.speak('x');
    await speech.stop();
    await speech.release();
  });

  test('a PlatformException: unavailable, nothing throws', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'boom'),
    );
    const speech = ChannelSpeech();
    expect(await speech.prepare('it'), SpeechStatus.unavailable);
    expect(await speech.openSettings(), isFalse);
    await speech.speak('x');
    await speech.release();
  });

  test('the native answers map to the status', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 'noVoice');
    expect(await const ChannelSpeech().prepare('en'), SpeechStatus.noVoice);
    messenger.setMockMethodCallHandler(channel, (call) async => 'ready');
    expect(await const ChannelSpeech().prepare('en'), SpeechStatus.ready);
  });
}
