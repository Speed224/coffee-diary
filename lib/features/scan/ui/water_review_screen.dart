import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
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
import '../data/water_scan_models.dart';
import 'label_reading.dart';
import 'scan_review_parts.dart';

/// "Check the label" for a water: one chip per value read; pops a
/// [WaterPrefill] (Fill) or null (Close, or nothing read). Never saves.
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
    setState(() => _chosen = null);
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

  void _fill() {
    final scan = _reading.result;
    if (scan == null || _readings.isEmpty) return context.pop();
    context.pop(
      WaterPrefill(
        values: {
          for (final p in WaterParam.values)
            if (_selected.contains(p)) p: ?_readings[p]?.value,
        },
        notes: _addToNotes ? scan.lines.join('\n') : null,
      ),
    );
  }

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

  Widget _body(AppLocalizations l10n) {
    final scan = _reading.result;
    if (_reading.loading || scan == null || _readings.isEmpty) {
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
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Spacing.m,
        Spacing.m,
        Spacing.m,
        FloatingActionScaffold.clearance(context),
      ),
      children: [
        _sidesRow(),
        const SizedBox(height: Spacing.m),
        HelpHint(
          short: l10n.scanHintShort,
          title: l10n.scanHintTitle,
          body: l10n.scanHint,
        ),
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
    final found = _reading.result != null && _readings.isNotEmpty;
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
