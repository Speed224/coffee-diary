part of 'share_card_screen.dart';

class _Preview extends ConsumerStatefulWidget {
  const _Preview({required this.data});

  final ShareCardData data;

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  final _boundary = GlobalKey();
  ShareCardOptions? _options;
  bool _busy = false;

  /// Whether the card has been shown: until the photo is decoded and the
  /// text fit has settled, a progress indicator takes its place, so the card
  /// appears at once without its text shifting. Later option switches
  /// re-fit in place.
  bool _revealed = false;

  /// The card whose text fit has settled; Share and Save wait until it is the
  /// card shown now. A notifier, so reporting it does not rebuild the card (a
  /// rebuild restarts the fit).
  final _settled = ValueNotifier<ShareCard?>(null);

  /// The card widget, reused while its inputs are unchanged: an identical
  /// widget is not rebuilt, so the busy state does not restart the fit.
  ShareCard? _card;

  @override
  void dispose() {
    _settled.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _options ??= ShareCardOptions(brightness: Theme.of(context).brightness);
  }

  @override
  void didUpdateWidget(_Preview old) {
    super.didUpdateWidget(old);
    if (old.data.photoPath != widget.data.photoPath) _revealed = false;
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

  /// Captures the settled card and writes it to `exports/`.
  Future<(Uint8List, File)> _capture() async {
    await _untilSettled();
    final bytes = await captureShareCard(
      _boundary,
      background: ShareCard.backgroundOf(_options!),
    );
    final file = await ref
        .read(dataTransferProvider)
        .newExportFile(shareCardFileName(DateTime.now()));
    await file.writeAsBytes(bytes, flush: true);
    return (bytes, file);
  }

  /// Captures the card and hands it to [to]; any failure is one message.
  Future<void> _run(
    Future<void> Function(Uint8List bytes, File file, ScaffoldMessengerState m)
    to,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _run(
    (_, file, _) => ref
        .read(dataTransferProvider)
        .deliver(file, ExportDestination.share, 'image/png'),
  );

  Future<void> _saveAs(File file, ScaffoldMessengerState messenger) async {
    final done = context.l10n.exportSaved;
    final saved = await ref
        .read(dataTransferProvider)
        .deliver(file, ExportDestination.saveAs, 'image/png');
    if (saved) snackOn(messenger, done);
  }

  /// Asks Gallery or a location, then saves there.
  Future<void> _save() async {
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

  /// The card for the current inputs, reusing the previous instance when
  /// they are unchanged.
  ShareCard _cardFor(ShareCardData data, ImageProvider? photo) {
    final options = _options!;
    final card = _card;
    if (card != null &&
        card.data == data &&
        card.options == options &&
        card.photo == photo) {
      return card;
    }
    late final ShareCard next;
    next = ShareCard(
      // A fresh subtree per option set: themed parts (chip borders) would
      // otherwise animate from the old theme and be captured mid-way.
      key: ObjectKey(options),
      data: data,
      options: options,
      photo: photo,
      onSettled: (fits) => _settled.value = fits ? next : null,
    );
    return _card = next;
  }

  /// The exact image on a lifted frame: an outline and a shadow keep a card
  /// in the app's own theme visible.
  Widget _frame(ShareCard card) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: scheme.outline)),
      child: Material(
        elevation: Spacing.s,
        shadowColor: scheme.shadow,
        child: RepaintBoundary(key: _boundary, child: card),
      ),
    );
  }

  /// Photo and Notes switches with the card theme toggle on the hand's side.
  Widget _controls({required bool photoSwitch}) {
    final l10n = context.l10n;
    final options = _options!;
    final data = widget.data;
    final dark = options.brightness == Brightness.dark;
    final left = ref.watch(handednessProvider).leftSide;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.s),
      child: Row(
        // The hand does not mirror in RTL: the toggle sits on its edge.
        textDirection: left ? TextDirection.ltr : TextDirection.rtl,
        children: [
          IconButton(
            isSelected: dark,
            icon: const Icon(Icons.light_mode_outlined),
            selectedIcon: const Icon(Icons.dark_mode_outlined),
            tooltip: l10n.shareCardDark,
            onPressed: () => setState(
              () => _options = options.copyWith(
                brightness: dark ? Brightness.light : Brightness.dark,
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photoSwitch)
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
                if (data.hasWater)
                  SwitchListTile(
                    title: Text(l10n.shareCardWater),
                    value: options.water,
                    onChanged: (v) =>
                        setState(() => _options = options.copyWith(water: v)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final data = widget.data;
    final path = data.photoPath;
    final photoState = path == null
        ? null
        : ref.watch(shareCardPhotoProvider(path));
    final precaching = photoState?.isLoading ?? false;
    final photo = photoState?.value;
    final card = _cardFor(data, photo);
    bool ready(ShareCard? settled) => !precaching && identical(settled, card);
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
                    child: ValueListenableBuilder(
                      valueListenable: _settled,
                      // The card stays laid out (its fit needs layout) but
                      // hidden until it is complete.
                      child: FittedBox(child: _frame(card)),
                      builder: (context, settled, framed) {
                        if (ready(settled)) _revealed = true;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Opacity(opacity: _revealed ? 1 : 0, child: framed),
                            if (!_revealed) const CircularProgressIndicator(),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          _controls(photoSwitch: photo != null),
          ValueListenableBuilder(
            valueListenable: _settled,
            builder: (context, settled, _) {
              final on = !_busy && ready(settled);
              return HandedActionArea(
                child: HandedActionPair(
                  primary: IconActionButton(
                    icon: Icons.share_outlined,
                    label: l10n.exportShare,
                    onPressed: on ? _share : null,
                  ),
                  secondary: IconActionButton(
                    tonal: true,
                    icon: Icons.save_alt,
                    label: l10n.shareCardSaveTitle,
                    onPressed: on ? _save : null,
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
