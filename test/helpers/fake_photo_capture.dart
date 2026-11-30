import 'dart:io';

import 'package:coffee_diary/core/platform/photo_capture.dart';

/// A [PhotoCapture] with scripted results; `normalize` copies the bytes.
class FakePhotoCapture implements PhotoCapture {
  /// Scripted [capture] results, consumed in order: a [File], null (cancel) or
  /// a [PhotoException]. Empty = cancel.
  final List<Object?> script = [];

  /// Sources passed to [capture], in order.
  final List<PhotoSource> sources = [];

  /// Set to make [normalize] throw.
  PhotoException? normalizeError;

  /// Number of [openAppSettings] calls.
  int settingsOpened = 0;

  @override
  Future<File?> capture(PhotoSource source, {required Directory dir}) async {
    sources.add(source);
    if (script.isEmpty) return null;
    final next = script.removeAt(0);
    if (next is PhotoException) throw next;
    return next as File?;
  }

  @override
  Future<void> normalize(
    File src,
    File dest, {
    int maxEdge = PhotoSpec.storedMaxEdge,
    int quality = PhotoSpec.storedQuality,
  }) async {
    final error = normalizeError;
    if (error != null) throw error;
    dest.parent.createSync(recursive: true);
    await src.copy(dest.path);
  }

  @override
  Future<void> openAppSettings() async => settingsOpened++;
}
