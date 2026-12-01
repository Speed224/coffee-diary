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
Future<Uint8List> captureShareCard(GlobalKey key) async {
  await WidgetsBinding.instance.endOfFrame;
  final boundary =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) {
    throw const ShareCardCaptureException('Share card is not on screen');
  }
  final ui.Image image = await boundary.toImage(
    pixelRatio: shareCardPixelRatio,
  );
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      throw const ShareCardCaptureException('Share card could not be encoded');
    }
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}
