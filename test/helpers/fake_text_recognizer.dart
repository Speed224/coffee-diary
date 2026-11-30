import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';

/// A [TextRecognizer] that returns scripted pages by image path.
class FakeTextRecognizer implements TextRecognizer {
  /// Pages by path; an unknown path reads as an empty page.
  final Map<String, OcrPage> pages = {};

  /// Set to make [recognize] throw (an [OcrException] or any other failure).
  Exception? error;

  /// Paths read, in order.
  final List<String> recognized = [];

  /// Number of [release] calls.
  int releases = 0;

  @override
  Future<OcrPage> recognize(
    String path, {
    int maxEdge = PhotoSpec.ocrMaxEdge,
  }) async {
    recognized.add(path);
    final e = error;
    if (e != null) throw e;
    return pages[path] ?? const OcrPage([]);
  }

  @override
  Future<void> release() async => releases++;
}
