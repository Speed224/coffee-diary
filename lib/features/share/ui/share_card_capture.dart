import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'share_card.dart';

/// The card could not be captured.
class ShareCardCaptureException implements Exception {
  /// Creates the exception.
  const ShareCardCaptureException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'ShareCardCaptureException: $message';
}

/// PNG bytes of the `RepaintBoundary` under [key], at 1080 x 1350 (ADR-0030).
///
/// Waits two frames so the capture sees a painted, settled card, then checks
/// the pixels: a capture whose main color is not [background] or that is
/// (almost) a single color is a broken raster (an all-black or transparent
/// image). It is retried once after two more frames; a second broken capture
/// throws instead of sharing a broken image.
Future<Uint8List> captureShareCard(
  GlobalKey key, {
  required Color background,
}) async {
  for (var attempt = 0; ; attempt++) {
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || !boundary.hasSize || boundary.size.isEmpty) {
      throw const ShareCardCaptureException('Share card is not on screen');
    }
    final ui.Image image = await boundary.toImage(
      pixelRatio: shareCardPixelRatio,
    );
    try {
      final rgba = await image.toByteData();
      if (rgba == null) {
        throw const ShareCardCaptureException('Share card could not be read');
      }
      if (shareCardLooksBroken(rgba, image.width, background)) {
        if (attempt == 0) continue;
        throw const ShareCardCaptureException('Share card capture is blank');
      }
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) {
        throw const ShareCardCaptureException(
          'Share card could not be encoded',
        );
      }
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      image.dispose();
    }
  }
}

/// Whether raw RGBA pixels ([width] px per row) are not a real card: the most
/// common color is not the card [background] (black or transparent raster), or
/// less than 1 % of the pixels differ from it (nothing drawn on it).
///
/// Samples every third pixel in both directions; a channel may differ by 2.
bool shareCardLooksBroken(ByteData rgba, int width, Color background) {
  const stride = 3;
  final height = rgba.lengthInBytes ~/ (4 * width);
  final counts = <int, int>{};
  var samples = 0;
  for (var y = 0; y < height; y += stride) {
    for (var x = 0; x < width; x += stride) {
      final pixel = rgba.getUint32((y * width + x) * 4);
      counts[pixel] = (counts[pixel] ?? 0) + 1;
      samples++;
    }
  }
  if (samples == 0) return true;
  final bg = _rgba(background);
  var onBackground = 0;
  var mostCommon = 0;
  var mostCommonPixel = 0;
  counts.forEach((pixel, n) {
    if (_near(pixel, bg)) onBackground += n;
    if (n > mostCommon) {
      mostCommon = n;
      mostCommonPixel = pixel;
    }
  });
  if (!_near(mostCommonPixel, bg)) return true;
  return samples - onBackground < samples / 100;
}

int _rgba(Color c) =>
    (c.r * 255).round() << 24 |
    (c.g * 255).round() << 16 |
    (c.b * 255).round() << 8 |
    (c.a * 255).round();

bool _near(int a, int b) {
  for (var shift = 0; shift < 32; shift += 8) {
    if ((((a >> shift) & 0xFF) - ((b >> shift) & 0xFF)).abs() > 2) {
      return false;
    }
  }
  return true;
}
