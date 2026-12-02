import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/photos/photo_providers.dart';

/// Width the card photo is decoded at (the card is 1080 px wide).
const shareCardPhotoWidth = 1080;

/// The card photo at [path], decoded (like `precacheImage`) and held in the
/// image cache while watched; null when the file is unreadable.
///
/// The share screen watches it as soon as it knows the path, before the card
/// data is complete, so the decode starts when the route is pushed and the
/// card never paints a photo band that is still decoding.
final shareCardPhotoProvider = FutureProvider.autoDispose
    .family<ImageProvider?, String>((ref, path) async {
      final file = ref.watch(photoStoreProvider).fileOf(path);
      final provider = ResizeImage(FileImage(file), width: shareCardPhotoWidth);
      final stream = provider.resolve(ImageConfiguration.empty);
      final hold = stream.completer?.keepAlive();
      ref.onDispose(() => hold?.dispose());
      final done = Completer<bool>();
      final listener = ImageStreamListener(
        (_, _) {
          if (!done.isCompleted) done.complete(true);
        },
        onError: (_, _) {
          if (!done.isCompleted) done.complete(false);
        },
      );
      stream.addListener(listener);
      try {
        return await done.future ? provider : null;
      } finally {
        // The keep-alive handle holds the image; the listener can go now.
        stream.removeListener(listener);
      }
    });
