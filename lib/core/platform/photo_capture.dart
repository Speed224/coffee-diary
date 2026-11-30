import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where a photo comes from.
enum PhotoSource {
  /// The system camera.
  camera,

  /// The system photo picker.
  gallery,
}

/// Image sizes for stored photos and OCR input (ADR-0022, ADR-0023).
abstract final class PhotoSpec {
  /// Long edge of a stored photo, in pixels.
  static const int storedMaxEdge = 1600;

  /// JPEG quality of a stored photo.
  static const int storedQuality = 85;

  /// Long edge of the upright copy given to text recognition.
  static const int ocrMaxEdge = 2560;
}

/// Why a capture or normalization failed.
enum PhotoProblem {
  /// The user denied camera access (iOS).
  cameraDenied,

  /// The device has no camera app.
  noCamera,

  /// The file is not an image the device can decode.
  unreadable,

  /// Another capture is already open.
  busy,

  /// Anything else.
  failed,
}

/// A capture or normalization problem.
class PhotoException implements Exception {
  /// Creates the exception.
  const PhotoException(this.problem);

  /// What went wrong.
  final PhotoProblem problem;

  @override
  String toString() => 'PhotoException(${problem.name})';
}

/// Camera, gallery and image normalization through the OS (ADR-0022).
///
/// [ChannelPhotoCapture] is the implementation; tests use `FakePhotoCapture`.
abstract interface class PhotoCapture {
  /// Copies the captured or picked image into [dir]; null = cancelled.
  /// Throws [PhotoException].
  Future<File?> capture(PhotoSource source, {required Directory dir});

  /// Writes [src] to [dest] upright, at most [maxEdge] px on the long edge,
  /// JPEG [quality], without any metadata. Throws [PhotoException].
  Future<void> normalize(
    File src,
    File dest, {
    int maxEdge = PhotoSpec.storedMaxEdge,
    int quality = PhotoSpec.storedQuality,
  });

  /// Opens the app's page in the system settings.
  Future<void> openAppSettings();
}

/// The [PhotoCapture] on the `coffee_diary/photos` platform channel.
///
/// Cancel is `null`; error codes become [PhotoException]; a missing plugin is
/// not swallowed (these are user-visible actions, as in ADR-0019).
class ChannelPhotoCapture implements PhotoCapture {
  /// Creates the capture; [channel] is injectable for tests.
  const ChannelPhotoCapture({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/photos',
  );

  /// The channel used.
  final MethodChannel channel;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw PhotoException(
        PhotoProblem.values.firstWhere(
          (p) => p.name == e.code,
          orElse: () => PhotoProblem.failed,
        ),
      );
    }
  }

  @override
  Future<File?> capture(PhotoSource source, {required Directory dir}) async {
    final path = await _invoke<String>('capture', {
      'source': source.name,
      'dir': dir.path,
    });
    return path == null ? null : File(path);
  }

  @override
  Future<void> normalize(
    File src,
    File dest, {
    int maxEdge = PhotoSpec.storedMaxEdge,
    int quality = PhotoSpec.storedQuality,
  }) => _invoke<void>('normalize', {
    'src': src.path,
    'dest': dest.path,
    'maxEdge': maxEdge,
    'quality': quality,
  });

  @override
  Future<void> openAppSettings() => _invoke<void>('openAppSettings');
}

/// The photo capture; tests override it with `FakePhotoCapture`.
final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => const ChannelPhotoCapture(),
);
