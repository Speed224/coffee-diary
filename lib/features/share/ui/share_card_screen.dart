import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/export/data_transfer.dart';
import '../../../core/export/export_names.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/photos/photo_providers.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_providers.dart';
import '../data/share_card_data.dart';
import '../data/share_card_mapper.dart';
import 'share_card.dart';
import 'share_card_capture.dart';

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

/// Preview of the share card with its options, Share and Save to (spec m9 §4.2).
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
        if (coffee.value != null) {
          data = coffeeCardData(l10n, locale, coffee.value!);
        }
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

class _Preview extends ConsumerStatefulWidget {
  const _Preview({required this.data});

  final ShareCardData data;

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  final _boundary = GlobalKey();
  ShareCardOptions? _options;
  ImageProvider? _photo;
  String? _photoFor;
  bool _precaching = false;
  bool _busy = false;

  /// Holds the decoded photo in the image cache while it is offered, so the
  /// card never paints a photo band that is still decoding.
  ImageStreamCompleterHandle? _photoHold;

  /// The card whose text fit has settled; Share and Save wait until it is the
  /// card shown now. A notifier, so reporting it does not rebuild the card (a
  /// rebuild restarts the fit).
  final _settled = ValueNotifier<ShareCard?>(null);

  /// The card widget, reused while its inputs are unchanged: an identical
  /// widget is not rebuilt, so the busy state does not restart the fit.
  ShareCard? _card;

  @override
  void dispose() {
    _photoHold?.dispose();
    _settled.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _options ??= ShareCardOptions(brightness: Theme.of(context).brightness);
    _loadPhoto();
  }

  @override
  void didUpdateWidget(_Preview old) {
    super.didUpdateWidget(old);
    _loadPhoto();
  }

  /// Precaches the photo once per path; an unreadable file means no photo.
  Future<void> _loadPhoto() async {
    final path = widget.data.photoPath;
    if (path == _photoFor) return;
    _photoFor = path;
    _photo = null;
    _photoHold?.dispose();
    _photoHold = null;
    if (path == null) {
      if (mounted) setState(() => _precaching = false);
      return;
    }
    final file = ref.read(photoStoreProvider).fileOf(path);
    final provider = ResizeImage(FileImage(file), width: 1080);
    setState(() => _precaching = true);
    ImageProvider? ok = provider;
    try {
      await precacheImage(provider, context, onError: (_, _) => ok = null);
    } on Exception {
      ok = null;
    }
    if (!mounted || _photoFor != path) return;
    if (ok != null) {
      _photoHold = provider
          .resolve(createLocalImageConfiguration(context))
          .completer
          ?.keepAlive();
    }
    setState(() {
      _photo = ok;
      _precaching = false;
    });
  }

  /// Completes when the card shown now has settled (a tap can land in the
  /// same frame as a theme or photo switch); after [timeout] the capture goes
  /// ahead and its own pixel check decides.
  Future<void> _untilSettled({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    if (identical(_settled.value, _card)) return;
    final done = Completer<void>();
    void check() {
      if (identical(_settled.value, _card) && !done.isCompleted) {
        done.complete();
      }
    }

    _settled.addListener(check);
    try {
      await done.future.timeout(timeout, onTimeout: () {});
    } finally {
      _settled.removeListener(check);
    }
  }

  Future<void> _deliver(ExportDestination to) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final transfer = ref.read(dataTransferProvider);
    setState(() => _busy = true);
    try {
      final file = await runWithProgress(
        context,
        message: l10n.shareCardWorking,
        task: () async {
          await _untilSettled();
          final bytes = await captureShareCard(
            _boundary,
            background: ShareCard.backgroundOf(_options!),
          );
          final file = await transfer.newExportFile(
            shareCardFileName(DateTime.now()),
          );
          await file.writeAsBytes(bytes, flush: true);
          return file;
        },
      );
      final saved = await transfer.deliver(file, to, 'image/png');
      if (saved && to == ExportDestination.saveAs) {
        snackOn(messenger, l10n.exportSaved);
      }
    } on Exception {
      snackOn(messenger, l10n.shareCardFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final data = widget.data;
    final options = _options!;
    final idle = !_busy && !_precaching;
    final showPhotoSwitch = data.hasPhoto && _photo != null;
    final card = _card;
    if (card == null ||
        card.data != data ||
        card.options != options ||
        card.photo != _photo) {
      late final ShareCard next;
      next = ShareCard(
        // A fresh subtree per option set: themed parts (chip borders) would
        // otherwise animate from the old theme and be captured mid-way.
        key: ObjectKey(options),
        data: data,
        options: options,
        photo: _photo,
        onSettled: (fits) => _settled.value = fits ? next : null,
      );
      _card = next;
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shareCardTitle)),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.m),
              child: Center(
                child: Semantics(
                  image: true,
                  label: l10n.shareCardSemantics(data.title),
                  child: ExcludeSemantics(
                    child: FittedBox(
                      child: RepaintBoundary(key: _boundary, child: _card),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
            child: SegmentedButton<Brightness>(
              segments: [
                ButtonSegment(
                  value: Brightness.light,
                  label: Text(l10n.settingsThemeLight),
                ),
                ButtonSegment(
                  value: Brightness.dark,
                  label: Text(l10n.settingsThemeDark),
                ),
              ],
              selected: {options.brightness},
              onSelectionChanged: (s) => setState(
                () => _options = options.copyWith(brightness: s.first),
              ),
            ),
          ),
          if (showPhotoSwitch)
            SwitchListTile(
              title: Text(l10n.shareCardPhoto),
              value: options.photo,
              onChanged: (v) =>
                  setState(() => _options = options.copyWith(photo: v)),
            ),
          if (data.hasNotes)
            SwitchListTile(
              title: Text(l10n.shareCardNotes),
              value: options.notes,
              onChanged: (v) =>
                  setState(() => _options = options.copyWith(notes: v)),
            ),
          ValueListenableBuilder(
            valueListenable: _settled,
            builder: (context, settled, _) {
              final ready = idle && identical(settled, _card);
              return HandedActionArea(
                child: HandedActionPair(
                  primary: FilledButton.icon(
                    onPressed: ready
                        ? () => _deliver(ExportDestination.share)
                        : null,
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.exportShare),
                  ),
                  secondary: FilledButton.tonalIcon(
                    onPressed: ready
                        ? () => _deliver(ExportDestination.saveAs)
                        : null,
                    icon: const Icon(Icons.save_alt),
                    label: Text(l10n.exportSaveAs),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
