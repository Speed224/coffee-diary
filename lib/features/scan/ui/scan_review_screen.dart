import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_providers.dart';
import '../../stock/data/coffees_repository.dart';
import '../data/coffee_match.dart';
import '../data/scan_models.dart';
import '../data/scan_service.dart';
import 'label_reading.dart';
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
  late final ProviderSubscription<ScanService> _subscription;
  late final ScanService _service;
  late final LabelReading<LabelScan> _reading;
  bool _filling = false;
  bool _addToNotes = false;

  LabelScan? get _scan => _reading.result;
  bool get _loading => _reading.loading;

  /// The user's own choices by suggestion key; the rest follows the scan.
  final Map<String, bool> _toggled = {};

  /// The user's own choices of bag facts; the rest is on unless filled.
  final Map<BagFact, bool> _bagToggled = {};

  /// The user's choice of the altitude; null follows the form.
  bool? _altitudeToggled;

  bool get _altitudeOn => _altitudeToggled ?? !widget.request.altitudeFilled;
  (LabelScan, List<CoffeeView>, List<CoffeeMatch>)? _matchCache;

  @override
  void initState() {
    super.initState();
    // Keeps the autoDispose service alive until this screen is gone.
    _subscription = ref.listenManual(scanServiceProvider, (_, _) {});
    _service = _subscription.read();
    _reading = LabelReading(
      images: widget.request.images,
      parse: (images) => _service.read(images, filled: widget.request.filled),
    )..addListener(_changed);
    unawaited(_reading.read());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _reading.dispose();
    _subscription.close();
    super.dispose();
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
        altitude: _altitudeOn ? scan.altitude : null,
      );
      if (mounted) router.pop(prefill);
    } on Exception {
      snackOn(messenger, error);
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
    images: _reading.images,
    onView: (path) => unawaited(context.push(AppRoutes.photo, extra: path)),
    onAdd: _reading.canAddSide ? () => _reading.addSide(context, ref) : null,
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
      padding: EdgeInsets.fromLTRB(
        Spacing.m,
        Spacing.m,
        Spacing.m,
        FloatingActionScaffold.clearance(context),
      ),
      children: [
        if (matches.isNotEmpty)
          coffeeMatchCard(l10n, matches: matches, onAddBag: _addBag),
        _sidesRow(),
        const SizedBox(height: Spacing.m),
        HelpHint(
          short: l10n.scanHintShort,
          title: l10n.scanHintTitle,
          body: l10n.scanHint,
        ),
        for (final field in ScanField.values)
          if (scan.of(field).isNotEmpty) ...[
            const SizedBox(height: Spacing.m),
            _row(l10n, items, field, scan),
          ],
        if (scan.altitude case final altitude?) ...[
          const SizedBox(height: Spacing.m),
          ScanAltitudeRow(
            altitude: altitude,
            selected: _altitudeOn,
            replaces: widget.request.altitudeFilled,
            onChanged: (on) => setState(() => _altitudeToggled = on),
          ),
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
      scan.altitude != null ||
      (widget.request.newCoffee && scan.bag.present.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scan = _scan;
    final hasSuggestions = scan != null && _hasContent(scan);
    return FloatingActionScaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
        title: Text(l10n.scanTitle),
      ),
      body: _body(l10n),
      action: LabelFab(
        label: hasSuggestions ? l10n.scanFill : l10n.scanContinue,
        onPressed: _loading || _filling
            ? null
            : hasSuggestions
            ? _fill
            : () => context.pop(),
      ),
    );
  }
}
