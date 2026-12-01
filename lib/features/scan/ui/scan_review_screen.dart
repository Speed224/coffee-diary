import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/photos/photo_flow.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_providers.dart';
import '../../stock/data/coffees_repository.dart';
import '../data/coffee_match.dart';
import '../data/scan_models.dart';
import '../data/scan_service.dart';
import 'scan_labels.dart';
import 'scan_match_card.dart';
import 'scan_review_parts.dart';

/// "Check the label": reads the photo(s) and lets the user pick the values
/// that go into the coffee form. Pops a [CoffeePrefill], a [ScanAddBag] (the
/// label is a coffee the user already has), or null when skipped; it never
/// saves anything.
class ScanReviewScreen extends ConsumerStatefulWidget {
  /// Opens the review for [request].
  const ScanReviewScreen({required this.request, super.key});

  /// The images to read and the fields the form already has.
  final ScanRequest request;

  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  static const _maxSides = 3;

  late final List<String> _images = [...widget.request.images];
  final List<File> _sides = [];
  late final ProviderSubscription<ScanService> _subscription;
  late final ScanService _service;
  LabelScan? _scan;
  bool _loading = true;
  bool _filling = false;
  bool _addToNotes = false;
  int _generation = 0;

  /// The user's own choices by suggestion key; the rest follows the scan.
  final Map<String, bool> _toggled = {};

  /// The user's own choices of bag facts; the rest is on unless filled.
  final Map<BagFact, bool> _bagToggled = {};
  (LabelScan, List<CoffeeView>, List<CoffeeMatch>)? _matchCache;

  @override
  void initState() {
    super.initState();
    // Keeps the autoDispose service alive until this screen is gone.
    _subscription = ref.listenManual(scanServiceProvider, (_, _) {});
    _service = _subscription.read();
    unawaited(_read());
  }

  @override
  void dispose() {
    _subscription.close();
    for (final side in _sides) {
      unawaited(deleteCapture(side));
    }
    super.dispose();
  }

  Future<void> _read() async {
    final generation = ++_generation;
    setState(() => _loading = true);
    LabelScan? scan;
    try {
      scan = await _service.read(_images, filled: widget.request.filled);
    } on Exception {
      scan = null; // OcrException or any failure: shown as the failed state
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _scan = scan;
      _loading = false;
    });
  }

  Future<void> _addSide() async {
    final taken = await takePhoto(context, ref, keep: false);
    if (taken == null) return;
    if (!mounted) {
      await deleteCapture(taken.original);
      return;
    }
    _sides.add(taken.original);
    _images.add(taken.original.path);
    await _read();
  }

  bool _isOn(ScanSuggestion s) =>
      _toggled[s.key] ?? (_scan?.preselected.contains(s.key) ?? false);

  Set<BagFact> get _bagOn => {
    for (final f in _scan?.bag.present ?? const <BagFact>{})
      if (_bagToggled[f] ?? !widget.request.bagFilled.contains(f)) f,
  };

  /// The user's coffees the label probably is (new coffees only).
  List<CoffeeMatch> _matches(LabelScan scan) {
    if (!widget.request.newCoffee) return const [];
    final views = ref.watch(coffeeViewsProvider).value;
    if (views == null) return const [];
    final cached = _matchCache;
    if (cached != null &&
        identical(cached.$1, scan) &&
        identical(cached.$2, views)) {
      return cached.$3;
    }
    final found = matchCoffees(scan, views.map(knownCoffee));
    _matchCache = (scan, views, found);
    return found;
  }

  void _addBag(KnownCoffee coffee, {required bool usePhoto}) => context.pop(
    ScanAddBag(
      coffeeId: coffee.id,
      bag: _scan!.bag.only(_bagOn),
      usePhoto: usePhoto,
    ),
  );

  Future<void> _fill() async {
    final scan = _scan;
    if (scan == null) return context.pop();
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final error = context.l10n.commonSaveError;
    setState(() => _filling = true);
    try {
      final prefill = await _service.accept(
        [
          for (final s in scan.suggestions)
            if (_isOn(s)) s,
        ],
        notes: _addToNotes ? scan.lines.join('\n') : null,
        bag: widget.request.newCoffee ? scan.bag.only(_bagOn) : null,
      );
      if (mounted) router.pop(prefill);
    } on Exception {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
      if (mounted) setState(() => _filling = false);
    }
  }

  String _chipLabel(
    AppLocalizations l10n,
    Map<String, CatalogItem?> items,
    ScanSuggestion s,
  ) {
    final item = items[s.itemId];
    return item == null ? s.text : catalogLabel(l10n, item);
  }

  Widget _row(
    AppLocalizations l10n,
    Map<String, CatalogItem?> items,
    ScanField field,
    LabelScan scan,
  ) {
    final options = scan.of(field);
    return ChipsField<ScanSuggestion>(
      label: scanFieldLabel(l10n, field),
      options: options,
      selected: {
        for (final o in options)
          if (_isOn(o)) o,
      },
      onChanged: (chosen) => setState(() {
        for (final o in options) {
          _toggled[o.key] = chosen.contains(o);
        }
      }),
      labelOf: (s) => _chipLabel(l10n, items, s),
      iconOf: (s) => s.isNew ? Icons.add : null,
      semanticOf: (s) => s.isNew
          ? '${l10n.scanNewValue}: ${_chipLabel(l10n, items, s)}'
          : null,
      multiple: field.multiple,
      allowNone: true,
      helperText: !widget.request.filled.contains(field)
          ? null
          : field.multiple
          ? l10n.scanAdds
          : l10n.scanReplaces,
    );
  }

  Widget _sidesRow() => ScanSidesRow(
    images: _images,
    onView: (path) => unawaited(context.push(AppRoutes.photo, extra: path)),
    onAdd: _images.length < _maxSides && !_loading ? _addSide : null,
  );

  Widget _body(AppLocalizations l10n) {
    final scan = _scan;
    if (_loading || scan == null || !_hasContent(scan)) {
      return ScanStatus(
        sides: _loading ? null : _sidesRow(),
        failed: scan == null,
      );
    }
    final items = <String, CatalogItem?>{
      for (final kind in CatalogKind.values)
        for (final item
            in ref.watch(catalogItemsProvider(kind)).value ??
                const <CatalogItem>[])
          item.id: item,
    };
    final matches = _matches(scan);
    return ListView(
      padding: const EdgeInsets.all(Spacing.m),
      children: [
        if (matches.isNotEmpty)
          ScanMatchCard(matches: matches, onAddBag: _addBag),
        _sidesRow(),
        const SizedBox(height: Spacing.m),
        Text(l10n.scanHint),
        for (final field in ScanField.values)
          if (scan.of(field).isNotEmpty) ...[
            const SizedBox(height: Spacing.m),
            _row(l10n, items, field, scan),
          ],
        if (widget.request.newCoffee && scan.bag.present.isNotEmpty) ...[
          const SizedBox(height: Spacing.m),
          ScanBagRow(
            bag: scan.bag,
            selected: _bagOn,
            onChanged: (on) => setState(() {
              for (final f in scan.bag.present) {
                _bagToggled[f] = on.contains(f);
              }
            }),
          ),
        ],
        const SizedBox(height: Spacing.m),
        ScanAllText(
          lines: scan.lines,
          addToNotes: _addToNotes,
          onAddToNotes: (on) => setState(() => _addToNotes = on),
        ),
      ],
    );
  }

  bool _hasContent(LabelScan scan) =>
      scan.suggestions.isNotEmpty ||
      (widget.request.newCoffee && scan.bag.present.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scan = _scan;
    final hasSuggestions = scan != null && _hasContent(scan);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
        title: Text(l10n.scanTitle),
      ),
      body: _body(l10n),
      bottomNavigationBar: HandedActionArea(
        child: FilledButton(
          onPressed: _loading || _filling
              ? null
              : hasSuggestions
              ? _fill
              : () => context.pop(),
          child: Text(hasSuggestions ? l10n.scanFill : l10n.scanContinue),
        ),
      ),
    );
  }
}
