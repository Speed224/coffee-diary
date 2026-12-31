import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/water_judgement.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/equipment/water_params.dart';
import '../../../core/equipment/water_values.dart';
import '../../../core/equipment/waters_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/photos/photo_flow.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/field_pair.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/number_field.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/numbers.dart';
import '../../scan/data/scan_models.dart';
import '../../scan/data/water_scan_models.dart';
import 'water_judgement_sheet.dart';

/// Creates a water, or edits water [waterId] (ADR-0039), starting from the
/// values of a label [prefill] ("Update this water", ADR-0046).
class WaterFormScreen extends ConsumerWidget {
  const WaterFormScreen({this.waterId, this.prefill, super.key});

  final String? waterId;

  /// Values read from a label, applied once when the form opens.
  final WaterPrefill? prefill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = waterId;
    final state = id == null ? null : ref.watch(waterProvider(id));
    final water = state?.value;
    if (id != null && water == null) return WaitingPage(of: [?state]);
    return _WaterForm(id: id, water: water, prefill: prefill);
  }
}

class _WaterForm extends ConsumerStatefulWidget {
  const _WaterForm({required this.id, required this.water, this.prefill});

  final String? id;
  final Water? water;
  final WaterPrefill? prefill;

  @override
  ConsumerState<_WaterForm> createState() => _WaterFormState();
}

class _WaterFormState extends ConsumerState<_WaterForm> {
  final _page = FormPageController();
  final _minerals = ExpansibleController();
  late final _name = TextEditingController(text: widget.water?.name);
  late final _brand = TextEditingController(text: widget.water?.brand);
  late final _notes = TextEditingController(text: widget.water?.notes);
  late WaterKind _kind = widget.water?.kind ?? WaterKind.bottled;
  // Created on first use (in build) so the numbers use the app language.
  late final Map<WaterParam, TextEditingController> _values = () {
    final locale = Localizations.localeOf(context).toString();
    final stored = widget.water?.values ?? const {};
    return {
      for (final p in WaterParam.values)
        p: TextEditingController(
          text: switch (stored[p]) {
            final v? => waterDigits(locale, v),
            null => '',
          },
        ),
    };
  }();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Once: the values need the app language for their digits.
    if (widget.prefill case final prefill? when !_prefilled) {
      _prefilled = true;
      _apply(prefill);
    }
  }

  bool _prefilled = false;

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _notes.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    _minerals.dispose();
    super.dispose();
  }

  /// The typed values that parse (blank = absent).
  WaterValues get _typed => {
    for (final MapEntry(key: p, value: c) in _values.entries)
      p: ?parseDecimal(c.text),
  };

  /// Whether the text of [p] fails the shared rule.
  bool _invalid(WaterParam p) {
    final text = _values[p]!.text.trim();
    if (text.isEmpty) return false;
    final v = parseDecimal(text);
    if (v == null) return true;
    try {
      checkWaterValues({p: v});
    } on ArgumentError {
      return true;
    }
    return false;
  }

  /// Save found an error: open "Other minerals" when it is in there.
  void _onInvalid() {
    if (WaterParam.values.any((p) => p.advanced && _invalid(p))) {
      _minerals.expand();
    }
  }

  Future<void> _readLabel() async {
    final taken = await takePhoto(context, ref, keep: false);
    if (taken == null) return;
    try {
      if (!mounted) return;
      final prefill = await context.push<WaterPrefill>(
        AppRoutes.scanWater,
        extra: WaterScanRequest(
          images: [taken.original.path],
          filled: {
            for (final MapEntry(key: p, value: c) in _values.entries)
              if (c.text.trim().isNotEmpty) p,
          },
          newWater: widget.id == null,
          nameFilled: _name.text.trim().isNotEmpty,
          brandFilled: _brand.text.trim().isNotEmpty,
        ),
      );
      if (prefill == null || !mounted) return;
      if (prefill.waterId case final id? when id != widget.id) {
        // "Update this water": its form takes the values instead, with
        // what was typed here.
        unawaited(
          GoRouter.of(context).pushReplacement(
            AppRoutes.waterEdit(id),
            extra: prefill.carrying(_typed, _notes.text),
          ),
        );
        return;
      }
      setState(() => _apply(prefill));
    } finally {
      await deleteCapture(taken.original);
    }
  }

  /// Writes [prefill] into the fields and marks the form edited.
  void _apply(WaterPrefill prefill) {
    final locale = Localizations.localeOf(context).toString();
    for (final MapEntry(key: p, value: v) in prefill.values.entries) {
      _values[p]!.text = waterDigits(locale, v);
    }
    if (prefill.name case final name?) _name.text = name;
    if (prefill.brand case final brand?) _brand.text = brand;
    _notes.text = appendNotes(_notes.text, prefill.notes);
    _page.markDirty();
    if (prefill.values.keys.any((p) => p.advanced)) _minerals.expand();
  }

  Future<void> _save(String name, String? notes) async {
    final draft = WaterDraft(
      name: name,
      brand: _brand.text,
      kind: _kind,
      notes: notes,
      values: _typed,
    );
    final repo = ref.read(watersRepositoryProvider);
    final id = widget.id;
    if (id == null) {
      await repo.create(draft);
    } else {
      await repo.update(id, draft);
    }
    if (mounted) context.pop();
  }

  Widget _field(AppLocalizations l10n, WaterParam p) => NumberField(
    label: waterParamLabel(l10n, p),
    controller: _values[p],
    decimals: p.decimals,
    min: p.min,
    max: p.max,
    suffixText: waterUnitLabel(l10n, p.unit),
  );

  /// A muted `bodySmall` text (derived values, preset hint).
  Widget _muted(String text) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// The derived values, then "For coffee" with the verdict chip and "?",
  /// updated as the user types (ADR-0040).
  Widget _readout(AppLocalizations l10n, String locale) => ListenableBuilder(
    listenable: Listenable.merge(_values.values.toList()),
    builder: (context, _) {
      final typed = _typed;
      final lines = waterDerived(l10n, locale, typed);
      final judgement = judgeWater(typed);
      final verdict = judgement.verdict;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lines.isNotEmpty) _muted(lines.join('\n')),
          Row(
            spacing: Spacing.s,
            children: [
              Text(l10n.waterForCoffee),
              Flexible(
                child: StatusChip(
                  label: waterVerdictLabel(l10n, verdict),
                  tone: waterVerdictTone(verdict),
                ),
              ),
              HelpButton(
                tooltip: l10n.waterJudgeHelp,
                onPressed: () => showWaterJudgementSheet(context, judgement),
              ),
            ],
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    Widget f(WaterParam p) => _field(l10n, p);
    return NameFormPage(
      title: widget.water == null ? l10n.waterNew : l10n.waterEditTitle,
      nameLabel: l10n.fieldName,
      nameController: _name,
      withNotes: true,
      notesController: _notes,
      controller: _page,
      onInvalid: _onInvalid,
      onSave: _save,
      children: [
        TextFormField(
          controller: _brand,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: l10n.fieldBrand),
        ),
        ChipsField<WaterKind>(
          label: l10n.waterKindLabel,
          options: WaterKind.values,
          selected: {_kind},
          labelOf: (k) => waterKindLabel(l10n, k),
          onChanged: (s) {
            if (s.isEmpty) return;
            setState(() => _kind = s.first);
            _page.markDirty();
          },
        ),
        SectionHeader(l10n.waterAnalysis),
        // Values from an online source change with each analysis (ADR-0043).
        if (widget.id case final id?
            when ref
                    .watch(sourceTagsProvider('waters'))
                    .value
                    ?.containsKey(id) ??
                false)
          HelpHint(
            short: l10n.waterPresetHintShort,
            title: l10n.waterPresetHintTitle,
            body: l10n.waterPresetHint,
          ),
        HandedAlign(
          child: OutlinedButton.icon(
            onPressed: _readLabel,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(l10n.photoReadLabel),
          ),
        ),
        f(WaterParam.tds),
        FieldPair(f(WaterParam.calcium), f(WaterParam.magnesium)),
        FieldPair(f(WaterParam.bicarbonate), f(WaterParam.ph)),
        f(WaterParam.conductivity),
        _readout(l10n, locale),
        ExpansionTile(
          controller: _minerals,
          maintainState: true,
          initiallyExpanded: [
            ...?widget.water?.values.keys,
            ...?widget.prefill?.values.keys,
          ].any((p) => p.advanced),
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          childrenPadding: const EdgeInsets.only(top: Spacing.s),
          title: Text(l10n.waterOtherMinerals),
          subtitle: Text(l10n.waterOtherMineralsHint),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Spacing.m,
              children: [
                FieldPair(f(WaterParam.sodium), f(WaterParam.potassium)),
                FieldPair(f(WaterParam.chloride), f(WaterParam.sulfate)),
                f(WaterParam.nitrate),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
