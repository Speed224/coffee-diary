import 'dart:io';

import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('coffee_diary/photos');
  const photos = ChannelPhotoCapture();
  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    reply = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final r = reply(call);
      if (r is PlatformException) throw r;
      return r;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('capture sends source and dir, returns the file', () async {
    reply = (_) => '/tmp/captures/a.jpg';
    final file = await photos.capture(
      PhotoSource.gallery,
      dir: Directory('/tmp/captures'),
    );
    expect(file?.path, '/tmp/captures/a.jpg');
    expect(calls.single.method, 'capture');
    expect(calls.single.arguments, {
      'source': 'gallery',
      'dir': '/tmp/captures',
    });
  });

  test('cancel is null', () async {
    expect(
      await photos.capture(PhotoSource.camera, dir: Directory('/x')),
      isNull,
    );
  });

  test('normalize sends the documented arguments', () async {
    await photos.normalize(File('/a.heic'), File('/b.jpg'));
    expect(calls.single.method, 'normalize');
    expect(calls.single.arguments, {
      'src': '/a.heic',
      'dest': '/b.jpg',
      'maxEdge': 1600,
      'quality': 85,
    });
  });

  test('openAppSettings calls the channel', () async {
    await photos.openAppSettings();
    expect(calls.single.method, 'openAppSettings');
  });

  test('error codes map to problems, unknown ones to failed', () async {
    for (final p in PhotoProblem.values) {
      reply = (_) => PlatformException(code: p.name);
      await expectLater(
        photos.capture(PhotoSource.camera, dir: Directory('/x')),
        throwsA(isA<PhotoException>().having((e) => e.problem, 'problem', p)),
      );
    }
    reply = (_) => PlatformException(code: 'io');
    await expectLater(
      photos.normalize(File('/a'), File('/b')),
      throwsA(
        isA<PhotoException>().having(
          (e) => e.problem,
          'problem',
          PhotoProblem.failed,
        ),
      ),
    );
  });

  test('cameraDenied and noCamera map to their problems', () async {
    for (final code in ['cameraDenied', 'noCamera']) {
      reply = (_) => PlatformException(code: code);
      await expectLater(
        photos.capture(PhotoSource.camera, dir: Directory('/x')),
        throwsA(
          isA<PhotoException>().having((e) => e.problem.name, 'problem', code),
        ),
      );
    }
  });

  test('a cancel from the gallery is null too', () async {
    reply = (_) => null;
    expect(
      await photos.capture(PhotoSource.gallery, dir: Directory('/x')),
      isNull,
    );
    expect(calls.single.arguments, containsPair('source', 'gallery'));
  });

  test('a missing plugin is not swallowed', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(
      photos.capture(PhotoSource.camera, dir: Directory('/x')),
      throwsA(isA<MissingPluginException>()),
    );
    await expectLater(
      photos.normalize(File('/a'), File('/b')),
      throwsA(isA<MissingPluginException>()),
    );
    await expectLater(
      photos.openAppSettings(),
      throwsA(isA<MissingPluginException>()),
    );
  });

  test('normalize errors map: unreadable stays unreadable', () async {
    reply = (_) => PlatformException(code: 'unreadable');
    await expectLater(
      photos.normalize(File('/a'), File('/b')),
      throwsA(
        isA<PhotoException>().having(
          (e) => e.problem,
          'problem',
          PhotoProblem.unreadable,
        ),
      ),
    );
  });
}
