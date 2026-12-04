part of 'share_card_screen.dart';

class _Preview extends ConsumerStatefulWidget {
  const _Preview({required this.data, required this.target});

  final ShareCardData data;
  final ShareTarget target;

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview>
    with ImageShareActions<_Preview> {
  final _boundary = GlobalKey();
  ShareCardOptions? _options;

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

  @override
  GlobalKey get boundaryKey => _boundary;

  @override
  Color get imageBackground => ShareCard.backgroundOf(_options!);

  @override
  String imageFileName(DateTime now) => shareCardFileName(now);

  @override
  Future<void> beforeCapture() => _untilSettled();

  /// The import link text of a coffee card while its switch is on.
  @override
  String? get imageShareText {
    final link = widget.data.link;
    return link == null || !_options!.link
        ? null
        : context.l10n.coffeeShareText(widget.data.title, link);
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

  /// Photo, Notes, Water and Link switches with the card theme toggle.
  Widget _controls() {
    final l10n = context.l10n;
    final options = _options!;
    final data = widget.data;
    return CardControls(
      brightness: options.brightness,
      onBrightness: (b) =>
          setState(() => _options = options.copyWith(brightness: b)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (data.hasImage)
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
          if (data.link != null)
            SwitchListTile(
              title: Text(l10n.shareCardLink),
              subtitle: data.linkShortened && options.link
                  ? Text(l10n.coffeeQrShortened)
                  : null,
              value: options.link,
              onChanged: (v) =>
                  setState(() => _options = options.copyWith(link: v)),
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
      appBar: AppBar(
        title: Text(l10n.shareCardTitle),
        actions: [
          if (widget.target case ShareCoffee(:final coffeeId))
            IconButton(
              icon: const Icon(Icons.qr_code_2),
              tooltip: l10n.coffeeQrAction,
              onPressed: () => context.push(AppRoutes.coffeeQr(coffeeId)),
            ),
        ],
      ),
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
                      child: FittedBox(
                        child: CardFrame(boundary: _boundary, child: card),
                      ),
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
          _controls(),
          ValueListenableBuilder(
            valueListenable: _settled,
            builder: (context, settled, _) {
              final on = !busy && ready(settled);
              return HandedActionArea(
                child: HandedActionPair(
                  primary: IconActionButton(
                    icon: Icons.share_outlined,
                    label: l10n.exportShare,
                    onPressed: on ? shareImage : null,
                  ),
                  secondary: IconActionButton(
                    tonal: true,
                    icon: Icons.save_alt,
                    label: l10n.shareCardSaveTitle,
                    onPressed: on ? saveImage : null,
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
