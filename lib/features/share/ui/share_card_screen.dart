import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/export/data_transfer.dart';
import '../../../core/export/export_names.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_providers.dart';
import '../data/share_card_data.dart';
import '../data/share_card_mapper.dart';
import 'share_card.dart';
import 'share_card_capture.dart';
import 'share_card_photo.dart';

part 'share_card_preview.dart';

/// What the preview shows a card of.
sealed class ShareTarget {
  const ShareTarget();
}

/// The card of brew [brewId].
final class ShareBrew extends ShareTarget {
  /// Creates the target.
  const ShareBrew(this.brewId);

  /// The brew.
  final String brewId;
}

/// The card of coffee [coffeeId].
final class ShareCoffee extends ShareTarget {
  /// Creates the target.
  const ShareCoffee(this.coffeeId);

  /// The coffee.
  final String coffeeId;
}

/// Preview of the share card with its options, Share and Save (spec m9 §4.2).
///
/// This wrapper waits for the data and builds the card model; a missing row
/// closes the screen with a message.
class ShareCardScreen extends ConsumerWidget {
  /// Creates the screen for [target].
  const ShareCardScreen({required this.target, super.key});

  /// What to make a card of.
  final ShareTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    ShareCardData? data;
    Object? error;
    String? photoPath;
    switch (target) {
      case ShareBrew(:final brewId):
        ref.listen(brewEntryProvider(brewId), (_, next) {
          if (next.hasValue && next.value == null) {
            snack(context, context.l10n.brewMissing);
            leaveMissing(context);
          }
        });
        final brew = ref.watch(brewEntryProvider(brewId));
        final rating = ref.watch(ratingEntryProvider(brewId));
        final coffeeId = brew.value?.coffee?.id;
        final coffee = coffeeId == null
            ? null
            : ref.watch(coffeeViewProvider(coffeeId));
        error = brew.error ?? rating.error ?? coffee?.error;
        photoPath = coffee?.value?.coffee.photoPath;
        if (brew.value != null &&
            rating.hasValue &&
            (coffee == null || coffee.hasValue)) {
          data = brewCardData(
            l10n,
            locale,
            brew.value!,
            rating.value,
            coffee?.value,
          );
        }
      case ShareCoffee(:final coffeeId):
        ref.listen(coffeeViewProvider(coffeeId), (_, next) {
          if (next.hasValue && next.value == null) {
            snack(context, context.l10n.commonLoadError);
            leaveMissing(context);
          }
        });
        final coffee = ref.watch(coffeeViewProvider(coffeeId));
        error = coffee.error;
        photoPath = coffee.value?.coffee.photoPath;
        if (coffee.value != null) {
          data = coffeeCardData(l10n, locale, coffee.value!);
        }
    }
    // Starts the photo decode as soon as the path is known (often before
    // the rest of the data); listening keeps it alive without rebuilding.
    if (photoPath != null) {
      ref.listen(shareCardPhotoProvider(photoPath), (_, _) {});
    }
    if (data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: error != null
              ? Text(l10n.commonLoadError)
              : const CircularProgressIndicator(),
        ),
      );
    }
    return _Preview(data: data);
  }
}
