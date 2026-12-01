import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ocr_page.dart';
import 'photo_capture.dart';

export 'ocr_page.dart';

/// Text recognition failed.
class OcrException implements Exception {
  /// Creates the exception; [code] is `unreadable` or `failed`.
  const OcrException(this.code);

  /// `unreadable` (not a decodable image) or `failed`.
  final String code;

  @override
  String toString() => 'OcrException($code)';
}

/// On-device text recognition (ADR-0023).
///
/// [ChannelTextRecognizer] is the implementation; tests use
/// `FakeTextRecognizer`.
abstract interface class TextRecognizer {
  /// Reads the text of the image at [path], upright and scaled to at most
  /// [maxEdge] px. Throws [OcrException].
  Future<OcrPage> recognize(String path, {int maxEdge = PhotoSpec.ocrMaxEdge});

  /// Frees the engine; safe to call twice.
  Future<void> release();
}

/// The [TextRecognizer] on the `coffee_diary/ocr` platform channel.
class ChannelTextRecognizer implements TextRecognizer {
  /// Creates the recognizer; [channel] is injectable for tests.
  const ChannelTextRecognizer({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel('coffee_diary/ocr');

  /// The channel used.
  final MethodChannel channel;

  @override
  Future<OcrPage> recognize(
    String path, {
    int maxEdge = PhotoSpec.ocrMaxEdge,
  }) async {
    try {
      final map = await channel.invokeMethod<Map<Object?, Object?>>(
        'recognize',
        {'path': path, 'maxEdge': maxEdge},
      );
      final lines = map?['lines'];
      return OcrPage.fromJson(lines is List ? lines : const []);
    } on PlatformException catch (e) {
      // The review screen only shows "can't read": keep the cause in the log.
      debugPrint('OCR ${e.code}: ${e.message}');
      throw OcrException(e.code == 'unreadable' ? 'unreadable' : 'failed');
    }
  }

  @override
  Future<void> release() async {
    try {
      await channel.invokeMethod<void>('release');
    } on PlatformException {
      // Nothing to free.
    } on MissingPluginException {
      // Best effort: no engine, nothing to free.
    }
  }
}

/// The text recognizer; tests override it with `FakeTextRecognizer`.
final textRecognizerProvider = Provider<TextRecognizer>(
  (ref) => const ChannelTextRecognizer(),
);
