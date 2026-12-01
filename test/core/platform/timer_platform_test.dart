import 'package:coffee_diary/core/platform/keep_awake.dart';
import 'package:coffee_diary/core/platform/screen_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const screen = MethodChannel('coffee_diary/screen');
  final screenCalls = <Object?>[];

  setUp(() {
    screenCalls.clear();
    messenger.setMockMethodCallHandler(screen, (call) async {
      expect(call.method, 'keepAwake');
      screenCalls.add(call.arguments);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(screen, null));

  group('KeepAwake', () {
    test('sends the bool on the channel', () async {
      await const KeepAwake().set(true);
      await const KeepAwake().set(false);
      expect(screenCalls, [true, false]);
    });

    test('a missing handler is swallowed', () async {
      messenger.setMockMethodCallHandler(screen, null);
      await const KeepAwake().set(true);
    });

    test('a platform error is swallowed', () async {
      messenger.setMockMethodCallHandler(screen, (call) async {
        throw PlatformException(code: 'boom');
      });
      await const KeepAwake().set(true);
    });
  });

  test('ScreenChannel.setSplashTheme sends the theme mode name', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(screen, (call) async {
      calls.add('${call.method}:${call.arguments}');
      return null;
    });
    await const ScreenChannel().setSplashTheme(ThemeMode.dark);
    expect(calls, ['splashTheme:dark']);
  });
}
