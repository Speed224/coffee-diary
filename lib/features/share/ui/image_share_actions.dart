import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/export/data_transfer.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import 'share_card.dart';
import 'share_card_capture.dart';

/// The capture, file, Share and Save (Gallery or a location) machinery of an
/// image preview: the share card and the QR card use this one implementation
/// (R15). The state supplies what differs through the members below and
/// calls [shareImage] and [saveImage] from its buttons.
mixin ImageShareActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Whether a capture or delivery is running (buttons disabled).
  bool busy = false;

  /// The `RepaintBoundary` that wraps the exact image.
  GlobalKey get boundaryKey;

  /// The image's own background (the capture checks it is there).
  Color get imageBackground;

  /// Capture scale (logical size to pixels).
  double get imagePixelRatio => shareCardPixelRatio;

  /// File name of the image made at [now].
  String imageFileName(DateTime now);

  /// A text that travels with Share (never with Save); null for none.
  String? get imageShareText => null;

  /// Completes when the image shown is ready to be captured.
  Future<void> beforeCapture() async {}

  /// The PNG as it is delivered (e.g. with its print density).
  Uint8List finishImage(Uint8List png) => png;

  /// Captures the settled image and writes it to `exports/`.
  Future<(Uint8List, File)> _capture() async {
    await beforeCapture();
    final png = await captureShareCard(
      boundaryKey,
      background: imageBackground,
      pixelRatio: imagePixelRatio,
    );
    final bytes = finishImage(png);
    final file = await ref
        .read(dataTransferProvider)
        .newExportFile(imageFileName(DateTime.now()));
    await file.writeAsBytes(bytes, flush: true);
    return (bytes, file);
  }

  /// Captures the image and hands it to [to]; any failure is one message.
  Future<void> _run(
    Future<void> Function(Uint8List bytes, File file, ScaffoldMessengerState m)
    to,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      final (bytes, file) = await runWithProgress(
        context,
        message: l10n.shareCardWorking,
        task: _capture,
      );
      await to(bytes, file, messenger);
    } on Exception {
      snackOn(messenger, l10n.shareCardFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Opens the share sheet with the image (and [imageShareText]).
  Future<void> shareImage() {
    final text = imageShareText;
    return _run(
      (_, file, _) => ref
          .read(dataTransferProvider)
          .deliver(file, ExportDestination.share, 'image/png', text: text),
    );
  }

  Future<void> _saveAs(File file, ScaffoldMessengerState messenger) async {
    final done = context.l10n.exportSaved;
    final saved = await ref
        .read(dataTransferProvider)
        .deliver(file, ExportDestination.saveAs, 'image/png');
    if (saved) snackOn(messenger, done);
  }

  /// Asks Gallery or a location, then saves there.
  Future<void> saveImage() async {
    final l10n = context.l10n;
    final pick = await showPickSheet<bool>(
      context: context,
      title: l10n.shareCardSaveTitle,
      options: const [true, false],
      labelOf: (g) => g ? l10n.shareCardSaveGallery : l10n.shareCardSaveChoose,
      leadingOf: (g) =>
          Icon(g ? Icons.photo_library_outlined : Icons.folder_outlined),
    );
    if (pick == null || !mounted) return;
    final gallery = pick.value;
    await _run((bytes, file, messenger) async {
      if (!gallery) return _saveAs(file, messenger);
      final status = await ref
          .read(fileTransferProvider)
          .saveImageToGallery(
            bytes,
            fileName: file.uri.pathSegments.last,
            album: backupFolderName,
          );
      switch (status) {
        case GallerySaveStatus.saved:
          snackOn(messenger, l10n.shareCardSavedGallery);
        case GallerySaveStatus.denied:
          snackOn(messenger, l10n.shareCardGalleryDenied);
        case GallerySaveStatus.unsupported:
          snackOn(messenger, l10n.shareCardGalleryUnsupported);
          await _saveAs(file, messenger);
      }
    });
  }
}
