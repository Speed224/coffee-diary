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
      iconOf: (g) => g ? Icons.photo_library_outlined : Icons.folder_outlined,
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

  /// Photo and Notes switches with the card theme toggle on the hand's side.
  Widget _controls({required bool photoSwitch}) {
    final l10n = context.l10n;
    final options = _options!;
    final data = widget.data;
    final dark = options.brightness == Brightness.dark;
    final left = ref.watch(handednessProvider) == Handedness.left;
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
    final scheme = Theme.of(context).colorScheme;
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
                      // The exact image on a lifted frame: an outline and a
                      // shadow keep a card in the app's own theme visible.
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Material(
                          elevation: Spacing.s,
                          shadowColor: scheme.shadow,
                          child: RepaintBoundary(key: _boundary, child: _card),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _controls(photoSwitch: showPhotoSwitch),
          ValueListenableBuilder(
            valueListenable: _settled,
            builder: (context, settled, _) {
              final ready = idle && identical(settled, _card);
              return HandedActionArea(
                child: HandedActionPair(
                  primary: IconButton.filled(
                    onPressed: ready ? _share : null,
                    icon: const Icon(Icons.share_outlined),
                    tooltip: l10n.exportShare,
                  ),
                  secondary: IconButton.filledTonal(
                    onPressed: ready ? _save : null,
                    icon: const Icon(Icons.save_alt),
                    tooltip: l10n.shareCardSave,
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
