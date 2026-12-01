import 'package:coffee_diary/core/platform/google_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const auth = ChannelGoogleAuth();
  tearDown(
    () => messenger.setMockMethodCallHandler(
      ChannelGoogleAuth.defaultChannel,
      null,
    ),
  );

  test('error codes map to failures; no plugin means unavailable', () async {
    String? code;
    messenger.setMockMethodCallHandler(ChannelGoogleAuth.defaultChannel, (
      call,
    ) async {
      if (call.method == 'isAvailable') return true;
      throw PlatformException(code: code!);
    });
    expect(await auth.isAvailable(), isTrue);
    for (final (sent, failure) in [
      ('offline', GoogleAuthFailure.offline),
      ('needsUser', GoogleAuthFailure.needsUser),
      ('notSetUp', GoogleAuthFailure.notSetUp),
      ('unavailable', GoogleAuthFailure.unavailable),
      ('busy', GoogleAuthFailure.failed),
    ]) {
      code = sent;
      await expectLater(
        auth.driveToken(interactive: false, account: 'a@b.c'),
        throwsA(
          isA<GoogleAuthException>().having((e) => e.failure, 'f', failure),
        ),
      );
    }

    messenger.setMockMethodCallHandler(ChannelGoogleAuth.defaultChannel, null);
    expect(await auth.isAvailable(), isFalse);
    await expectLater(
      auth.revoke('a@b.c'),
      throwsA(
        isA<GoogleAuthException>().having(
          (e) => e.failure,
          'f',
          GoogleAuthFailure.unavailable,
        ),
      ),
    );
  });
}
