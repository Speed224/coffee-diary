import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/equipment/water_params.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/tokens.dart';
import '../data/label_water.dart';
import '../data/ocr_pages.dart';
import '../data/water_match.dart';
import '../data/water_scan_models.dart';
import 'label_reading.dart';
import 'scan_match_card.dart';
import 'scan_review_parts.dart';

/// "Check the label" for a water: one chip per value read, the name and
/// brand of a known water found in the text, and on a new water "Update this
/// water" (ADR-0046); pops a [WaterPrefill] (Fill, Update) or null (Close, or
/// nothing read). Never saves.
class WaterReviewScreen extends ConsumerStatefulWidget {
  /// Opens the review for [request].
  const WaterReviewScreen({required this.request, super.key});

  /// The images to read and the values the form already has.
  final WaterScanRequest request;

  @override
  ConsumerState<WaterReviewScreen> createState() => _WaterReviewScreenState();
}

class _WaterReviewScreenState extends ConsumerState<WaterReviewScreen> {
  late final ProviderSubscription<OcrPages> _subscription;
  late final LabelReading<WaterLabelScan> _reading;
  Set<WaterParam>? _chosen;
  bool _addToNotes = false;

  /// The user's own pick of the name and brand; absent follows the scan.
  final Map<_Text, String?> _picked = {};

  @override
  void initState() {
    super.initState();
    // Keeps the autoDispose engine alive until this screen is gone.
    _subscription = ref.listenManual(ocrPagesProvider, (_, _) {});
    final pages = _subscription.read();
    _reading = LabelReading(
      images: widget.request.images,
      parse: (images) async => readWaterLabel(await pages.read(images)),
    )..addListener(_changed);
    unawaited(_reading.read());
  }

  void _changed() {
    if (!mounted) return;
    // A new reading (another side) starts from its own preselection.
    setState(() {
      _chosen = null;
      _picked.clear();
    });
  }

  @override
  void dispose() {
    _reading.dispose();
    _subscription.close();
    super.dispose();
  }

  Map<WaterParam, WaterReading> get _readings =>
      _reading.result?.readings ?? const {};

  Set<WaterParam> get _selected =>
      _chosen ??
      {
        for (final p in _readings.keys)
          if (!widget.request.filled.contains(p)) p,
      };

  /// The user's waters the label probably is; set in [build], where the
  /// waters are watched, and read by the handlers.
  List<WaterMatch> _matches = const [];

  /// [_matches] of the last reading and waters, computed once per pair.
  (WaterLabelScan, List<Water>, List<WaterMatch>)? _matchCache;

  List<WaterMatch> _watchMatches() {
    final scan = _reading.result;
    final waters = ref.watch(watersProvider).value;
    if (scan == null || waters == null) return const [];
    final cached = _matchCache;
    if (cached != null &&
        identical(cached.$1, scan) &&
        identical(cached.$2, waters)) {
      return cached.$3;
    }
    final found = matchWaters(scan.lines, waters.map(knownWater));
    _matchCache = (scan, waters, found);
    return found;
  }

  /// The distinct names or brands of [matches], best first.
  List<String> _options(_Text field, List<WaterMatch> matches) => {
    for (final m in matches)
      if (field.of(m.water)?.trim() case final text? when text.isNotEmpty) text,
  }.toList();

  /// The picked name or brand: the user's choice, else the one option when
  /// the form has none.
  String? _pick(_Text field, List<WaterMatch> matches) {
    if (_picked.containsKey(field)) return _picked[field];
    final options = _options(field, matches);
    return options.length == 1 && !field.filled(widget.request)
        ? options.single
        : null;
  }

  WaterPrefill _prefill({String? waterId}) {
    final matches = _matches;
    return WaterPrefill(
      values: {
        for (final p in WaterParam.values)
          if (_selected.contains(p)) p: ?_readings[p]?.value,
      },
      notes: _addToNotes ? _reading.result?.lines.join('\n') : null,
      name: waterId == null ? _pick(_Text.name, matches) : null,
      brand: waterId == null ? _pick(_Text.brand, matches) : null,
      waterId: waterId,
    );
  }

  bool get _found =>
      _reading.result != null && (_readings.isNotEmpty || _matches.isNotEmpty);

  void _fill() => _found ? context.pop(_prefill()) : context.pop();

  String _chip(AppLocalizations l10n, String locale, WaterParam p) {
    final r = _readings[p]!;
    final value = formatWaterValue(l10n, locale, p, r.value);
    return l10n.waterReading(
      waterParamLabel(l10n, p),
      r.below ? '< $value' : value,
    );
  }

  Widget _sidesRow() => ScanSidesRow(
    images: _reading.images,
    onView: (path) => unawaited(context.push(AppRoutes.photo, extra: path)),
    onAdd: _reading.canAddSide ? () => _reading.addSide(context, ref) : null,
  );

  Widget _textRow(
    AppLocalizations l10n,
    _Text field,
    List<WaterMatch> matches,
  ) {
    final options = _options(field, matches);
    return ChipsField<String>(
      label: field.label(l10n),
      options: options,
      selected: {?_pick(field, matches)},
      onChanged: (s) => setState(() => _picked[field] = s.firstOrNull),
      labelOf: (s) => s,
      allowNone: true,
      helperText: field.filled(widget.request) ? l10n.scanReplaces : null,
    );
  }

  Widget _body(AppLocalizations l10n) {
    final scan = _reading.result;
    if (_reading.loading || scan == null || !_found) {
      return ScanStatus(
        sides: _reading.loading ? null : _sidesRow(),
        failed: scan == null,
      );
    }
    final locale = Localizations.localeOf(context).toString();
    final options = [
      for (final p in WaterParam.values)
        if (_readings.containsKey(p)) p,
    ];
    final replaces = options.any(widget.request.filled.contains);
    final matches = _matches;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Spacing.m,
        Spacing.m,
        Spacing.m,
        FloatingActionScaffold.clearance(context),
      ),
      children: [
        if (widget.request.newWater && matches.isNotEmpty)
          waterMatchCard(
            l10n,
            matches: matches,
            onUpdate: (w) => context.pop(_prefill(waterId: w.id)),
          ),
        _sidesRow(),
        const SizedBox(height: Spacing.m),
        HelpHint(
          short: l10n.scanHintShort,
          title: l10n.scanHintTitle,
          body: l10n.scanHint,
        ),
        for (final field in _Text.values)
          if (_options(field, matches).isNotEmpty) ...[
            const SizedBox(height: Spacing.m),
            _textRow(l10n, field, matches),
          ],
        if (options.isNotEmpty) ...[
          const SizedBox(height: Spacing.m),
          ChipsField<WaterParam>(
            label: l10n.waterScanValues,
            options: options,
            selected: _selected,
            onChanged: (s) => setState(() => _chosen = s),
            labelOf: (p) => _chip(l10n, locale, p),
            multiple: true,
            allowNone: true,
            helperText: replaces ? l10n.scanReplaces : null,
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    _matches = _watchMatches();
    final found = _found;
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
        label: found ? l10n.scanFill : l10n.scanContinue,
        onPressed: _reading.loading ? null : _fill,
      ),
    );
  }
}

/// The text fields a known water can fill.
enum _Text {
  name,
  brand;

  String? of(KnownWater w) => switch (this) {
    name => w.name,
    brand => w.brand,
  };

  String label(AppLocalizations l10n) => switch (this) {
    name => l10n.fieldName,
    brand => l10n.fieldBrand,
  };

  bool filled(WaterScanRequest r) => switch (this) {
    name => r.nameFilled,
    brand => r.brandFilled,
  };
}
