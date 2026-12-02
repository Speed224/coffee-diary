import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/text_recognizer.dart';

/// Recognizes label photos, caching each page by path (a side added later
/// does not read the earlier ones again).
class OcrPages {
  /// Reads with [_ocr].
  OcrPages(this._ocr);

  final TextRecognizer _ocr;
  final Map<String, OcrPage> _pages = {};

  /// The pages of [paths], in order. Throws [OcrException].
  Future<List<OcrPage>> read(List<String> paths) async {
    final pages = <OcrPage>[];
    for (final path in paths) {
      var page = _pages[path];
      if (page == null) {
        page = await _ocr.recognize(path);
        _pages[path] = page;
        assert(() {
          debugPrint('OCR page $path: ${page!.toJson()}');
          return true;
        }());
      }
      pages.add(page);
    }
    return pages;
  }

  /// Frees the recognizer.
  Future<void> release() => _ocr.release();
}

/// Pages for one review screen; the recognizer is released with it.
final ocrPagesProvider = Provider.autoDispose<OcrPages>((ref) {
  final pages = OcrPages(ref.watch(textRecognizerProvider));
  ref.onDispose(pages.release);
  return pages;
});
