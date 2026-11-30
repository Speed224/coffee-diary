import 'package:coffee_diary/core/platform/ocr_page.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('coffee_diary/ocr');
  const ocr = ChannelTextRecognizer();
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

  test('recognize sends path and maxEdge, parses sorted lines', () async {
    reply = (_) => {
      'lines': [
        {'text': 'B', 'left': 0.1, 'top': 0.5, 'width': 0.2, 'height': 0.05},
        {'text': ' ', 'left': 0.0, 'top': 0.0, 'width': 0.1, 'height': 0.1},
        {
          'text': 'A',
          'left': 0.1,
          'top': 0.2,
          'width': 1.5,
          'height': 0.05,
          'confidence': 0.9,
        },
      ],
    };
    final page = await ocr.recognize('/p.jpg');
    expect(calls.single.arguments, {'path': '/p.jpg', 'maxEdge': 2560});
    expect(page.lines.map((l) => l.text), ['A', 'B']);
    expect(page.lines.first.width, 1.0);
    expect(page.lines.first.confidence, 0.9);
  });

  test('a null reply is an empty page', () async {
    expect((await ocr.recognize('/p.jpg')).lines, isEmpty);
  });

  test('error codes map to unreadable or failed', () async {
    reply = (_) => PlatformException(code: 'unreadable');
    await expectLater(
      ocr.recognize('/p.jpg'),
      throwsA(isA<OcrException>().having((e) => e.code, 'code', 'unreadable')),
    );
    reply = (_) => PlatformException(code: 'boom');
    await expectLater(
      ocr.recognize('/p.jpg'),
      throwsA(isA<OcrException>().having((e) => e.code, 'code', 'failed')),
    );
  });

  test('release calls the channel and ignores errors', () async {
    await ocr.release();
    reply = (_) => PlatformException(code: 'x');
    await ocr.release();
    expect(calls.map((c) => c.method), ['release', 'release']);
  });

  test('a missing plugin is not turned into an OcrException', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(
      ocr.recognize('/p.jpg'),
      throwsA(isA<MissingPluginException>()),
    );
  });

  test('a reply without lines, or with a bad lines value, is empty', () async {
    for (final r in <Object?>[
      <Object?, Object?>{},
      {'lines': 'x'},
    ]) {
      reply = (_) => r;
      expect((await ocr.recognize('/p.jpg')).lines, isEmpty);
    }
  });

  test('boxes are clamped to 0..1, ties sort left to right', () async {
    reply = (_) => {
      'lines': [
        {'text': 'right', 'left': 0.6, 'top': 0.1, 'width': 0.1, 'height': 0.1},
        {'text': 'left', 'left': 0.1, 'top': 0.1, 'width': 0.1, 'height': 0.1},
        {'text': 'odd', 'left': -2, 'top': 0.9, 'width': 3, 'height': -1},
      ],
    };
    final lines = (await ocr.recognize('/p.jpg')).lines;
    expect(lines.map((l) => l.text), ['left', 'right', 'odd']);
    final odd = lines.last;
    expect((odd.left, odd.width, odd.height), (0.0, 1.0, 0.0));
  });

  test('OcrPage JSON round trips', () {
    final page = OcrPage.fromJson([
      {
        'text': 'A',
        'left': 0.1,
        'top': 0.2,
        'width': 0.3,
        'height': 0.1,
        'confidence': 0.5,
      },
    ]);
    final again = OcrPage.fromJson(page.toJson());
    expect(again.toJson(), page.toJson());
  });
}
