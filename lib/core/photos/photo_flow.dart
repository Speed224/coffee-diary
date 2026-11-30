import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../platform/photo_capture.dart';
import '../ui/choice_sheet.dart';
import '../ui/confirm_dialog.dart';
import '../ui/progress_dialog.dart';
import 'photo_providers.dart';
import 'photo_store.dart';

/// A photo the user took or picked.
class TakenPhoto {
  /// Creates the result.
  const TakenPhoto({required this.original, this.photoPath});

  /// The raw capture (in the temporary captures folder); the caller deletes it
  /// when done.
  final File original;

  /// The normalized copy in the photo store (pinned until saved); null when the
  /// photo was not kept.
  final String? photoPath;
}

/// Asks "Take a photo" or "Choose from gallery"; null = dismissed.
Future<PhotoSource?> pickPhotoSource(BuildContext context) async {
  final l10n = context.l10n;
  final picked = await showPickSheet<PhotoSource>(
    context: context,
    title: l10n.photoSourceTitle,
    options: PhotoSource.values,
    labelOf: (s) => switch (s) {
      PhotoSource.camera => l10n.photoTake,
      PhotoSource.gallery => l10n.photoChoose,
    },
    iconOf: (s) => switch (s) {
      PhotoSource.camera => Icons.photo_camera_outlined,
      PhotoSource.gallery => Icons.photo_library_outlined,
    },
  );
  return picked?.value;
}

/// Captures a photo from [source] (asked when null).
///
/// With [keep] the image is also normalized into the photo store (long edge,
/// JPEG, no metadata) behind a progress dialog and its pinned path returned.
/// Null = cancelled or failed; problems are shown here (a dialog or a
/// snackbar), never behind a sheet. This is the only capture path of the app.
Future<TakenPhoto?> takePhoto(
  BuildContext context,
  WidgetRef ref, {
  PhotoSource? source,
  bool keep = true,
}) async {
  final picked = source ?? await pickPhotoSource(context);
  if (picked == null || !context.mounted) return null;
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final capture = ref.read(photoCaptureProvider);
  final store = ref.read(photoStoreProvider);
  final captures = ref.read(capturesDirProvider);

  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> report(PhotoProblem problem) async {
    switch (problem) {
      case PhotoProblem.cameraDenied:
        final open = await showConfirmDialog(
          context: context,
          title: l10n.photoCameraDeniedTitle,
          message: l10n.photoCameraDeniedMessage,
          confirmLabel: l10n.photoOpenSettings,
        );
        if (open) await capture.openAppSettings();
      case PhotoProblem.noCamera:
        say(l10n.photoNoCamera);
      case PhotoProblem.unreadable:
        say(l10n.photoUnreadable);
      case PhotoProblem.busy:
        break;
      case PhotoProblem.failed:
        say(l10n.photoFailed);
    }
  }

  final File? original;
  try {
    captures.createSync(recursive: true);
    original = await capture.capture(picked, dir: captures);
  } on PhotoException catch (e) {
    if (context.mounted) await report(e.problem);
    return null;
  } on FileSystemException {
    say(l10n.photoFailed);
    return null;
  }
  final raw = original;
  if (raw == null) return null;
  if (!keep) return TakenPhoto(original: raw);
  if (!context.mounted) {
    await _quietDelete(raw);
    return null;
  }

  final path = store.newPath();
  final dest = store.fileOf(path);
  try {
    await runWithProgress<void>(
      context,
      message: l10n.photoSaving,
      task: () => capture.normalize(raw, dest),
    );
    return TakenPhoto(original: raw, photoPath: path);
  } on PhotoException catch (e) {
    await _discard(store, path, raw);
    if (context.mounted) await report(e.problem);
    return null;
  } on Exception {
    await _discard(store, path, raw);
    say(l10n.photoFailed);
    return null;
  }
}

Future<void> _discard(PhotoStore store, String path, File original) async {
  await _quietDelete(original);
  try {
    await store.delete(path);
  } on Exception {
    // Best effort: the janitor sweeps leftovers.
  }
}

/// Deletes [file], ignoring errors (temporary captures).
Future<void> _quietDelete(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on Exception {
    // Best effort.
  }
}

/// Deletes a temporary capture; errors are ignored.
Future<void> deleteCapture(File? file) async {
  if (file != null) await _quietDelete(file);
}
