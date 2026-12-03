/// One recognized line; the box is a fraction (0–1) of the upright image,
/// origin top-left.
class OcrLine {
  /// Creates a line; the box values are not clamped (see [OcrLine.fromJson]).
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.confidence,
  });

  /// Reads a line from the channel / fixture JSON, clamping the box to 0–1.
  factory OcrLine.fromJson(Map<String, Object?> json) {
    double box(String key) =>
        ((json[key] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0);
    return OcrLine(
      text: (json['text'] as String?) ?? '',
      left: box('left'),
      top: box('top'),
      width: box('width'),
      height: box('height'),
      confidence: (json['confidence'] as num?)?.toDouble(),
    );
  }

  /// The recognized text.
  final String text;

  /// Left edge, fraction of the image width.
  final double left;

  /// Top edge, fraction of the image height.
  final double top;

  /// Box width, fraction of the image width.
  final double width;

  /// Box height, fraction of the image height (the text size).
  final double height;

  /// Engine confidence 0–1, when the engine reports one.
  final double? confidence;

  /// The same box with [text] (a normalized reading of it).
  OcrLine withText(String text) => OcrLine(
    text: text,
    left: left,
    top: top,
    width: width,
    height: height,
    confidence: confidence,
  );

  /// JSON form (inverse of [OcrLine.fromJson]).
  Map<String, Object?> toJson() => {
    'text': text,
    'left': left,
    'top': top,
    'width': width,
    'height': height,
    if (confidence != null) 'confidence': confidence,
  };
}

/// The lines of one image, top to bottom then left to right.
class OcrPage {
  /// Creates a page from already ordered [lines].
  const OcrPage(this.lines);

  /// Reads a page from a JSON list; sorts by `top` then `left`, drops blanks.
  factory OcrPage.fromJson(List<Object?> json) {
    final lines = [
      for (final item in json)
        if (item is Map<Object?, Object?>) OcrLine.fromJson(item.cast()),
    ].where((l) => l.text.trim().isNotEmpty).toList();
    lines.sort((a, b) {
      final byTop = a.top.compareTo(b.top);
      return byTop != 0 ? byTop : a.left.compareTo(b.left);
    });
    return OcrPage(lines);
  }

  /// The recognized lines.
  final List<OcrLine> lines;

  /// JSON form (a list of lines).
  List<Object?> toJson() => [for (final l in lines) l.toJson()];
}
