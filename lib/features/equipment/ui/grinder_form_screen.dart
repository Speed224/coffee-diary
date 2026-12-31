import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grind_scale.dart';
import '../../../core/equipment/grinder_burrs.dart';
import '../../../core/equipment/grinders_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/field_pair.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/number_field.dart';
import '../../../core/ui/picker_field.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/numbers.dart';

/// Creates a grinder, or edits grinder [grinderId].
class GrinderFormScreen extends ConsumerWidget {
  const GrinderFormScreen({this.grinderId, super.key});

  final String? grinderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = grinderId;
    final state = id == null ? null : ref.watch(grinderProvider(id));
    final grinder = state?.value;
    if (id != null && grinder == null) return WaitingPage(of: [?state]);
    return _GrinderForm(id: id, grinder: grinder);
  }
}

class _GrinderForm extends ConsumerStatefulWidget {
  const _GrinderForm({required this.id, required this.grinder});

  final String? id;
  final Grinder? grinder;

  @override
  ConsumerState<_GrinderForm> createState() => _GrinderFormState();
}

class _GrinderFormState extends ConsumerState<_GrinderForm> {
  final _controller = FormPageController();
  // Created on first use (in build) so the numbers use the app language.
  late final _clickMin = _field(widget.grinder?.clickMin);
  late final _clickMax = _field(widget.grinder?.clickMax);
  late final _rpmMin = _field(widget.grinder?.rpmMin);
  late final _rpmMax = _field(widget.grinder?.rpmMax);
  late double _step = widget.grinder?.clickStep ?? clickSteps.first;
  late bool _reversed = widget.grinder?.dialReversed ?? false;
  late BurrType? _burrType = burrTypeOf(widget.grinder?.burrType);
  late int? _burrSize = widget.grinder?.burrSizeMm;
  // A burr type of a newer app (not shown) is kept until the user touches
  // the chips.
  bool _burrTouched = false;

  TextEditingController _field(num? v) {
    final locale = Localizations.localeOf(context).toString();
    return TextEditingController(
      text: v == null ? '' : NumberFormat('0.##', locale).format(v),
    );
  }

  @override
  void dispose() {
    _clickMin.dispose();
    _clickMax.dispose();
    _rpmMin.dispose();
    _rpmMax.dispose();
    super.dispose();
  }

  bool _blank(TextEditingController c) => c.text.trim().isEmpty;

  // Runs the shared rule on what is typed; null when it passes.
  String? _scaleError(
    AppLocalizations l10n, {
    required bool clicks,
    TextEditingController? only,
  }) {
    final anyClick = !_blank(_clickMin) || !_blank(_clickMax);
    try {
      checkGrinderScales(
        clickMin: clicks ? _num(_clickMin) : null,
        clickMax: clicks ? _num(_clickMax) : null,
        clickStep: clicks && anyClick ? _step : null,
        rpmMin: clicks ? null : _num(_rpmMin)?.round(),
        rpmMax: clicks ? null : _num(_rpmMax)?.round(),
      );
    } on ArgumentError catch (e) {
      // RangeError is an ArgumentError too.
      final message = _message(l10n, e);
      // "Multiple of 10" belongs to the field that is off, not to both.
      final v = only == null ? null : _num(only);
      final off = v == null || v.round() % rpmStep != 0;
      return message == l10n.grinderRpmMultiple && !off ? null : message;
    }
    return null;
  }

  String? _message(AppLocalizations l10n, ArgumentError e) {
    final text = '${e.message}';
    if (text.contains('all or none') || text.contains('both or none')) {
      return l10n.grinderRangeBoth;
    }
    if (text.contains('not above min')) return l10n.grinderRangeOrder;
    if (text.contains('whole number of steps')) {
      return l10n.grinderRangeSteps(_step);
    }
    if (text.contains('too many steps')) return l10n.grinderRangeTooMany;
    if (text.contains('multiple of')) return l10n.grinderRpmMultiple;
    return null;
  }

  double? _num(TextEditingController c) => parseDecimal(c.text);

  Future<void> _save(String name, String? notes) async {
    final hasClicks = !_blank(_clickMin);
    final hasRpm = !_blank(_rpmMin);
    final draft = GrinderDraft(
      name: name,
      notes: notes,
      clickMin: hasClicks ? _num(_clickMin) : null,
      clickMax: hasClicks ? _num(_clickMax) : null,
      clickStep: hasClicks ? _step : null,
      rpmMin: hasRpm ? _num(_rpmMin)?.round() : null,
      rpmMax: hasRpm ? _num(_rpmMax)?.round() : null,
      burrType: _burrType,
      burrSizeMm: _burrType == BurrType.blade ? null : _burrSize,
      keepBurrType: _burrTouched ? null : widget.grinder?.burrType,
      dialReversed: _reversed,
    );
    final repo = ref.read(grindersRepositoryProvider);
    final id = widget.id;
    if (id == null) {
      await repo.create(draft);
    } else {
      await repo.update(id, draft);
    }
    if (mounted) context.pop();
  }

  /// Opens the size sheet: the common sizes plus the current one; a typed
  /// whole number of millimetres within range is accepted but not added to
  /// the list.
  Future<void> _pickSize(AppLocalizations l10n) async {
    final current = _burrSize;
    final options = <int?>[
      ...({...burrSizesMm, ?current}.toList()..sort()),
    ];
    final picked = await showChoiceSheet<int?>(
      context: context,
      title: l10n.grinderBurrSize,
      options: options,
      selected: current,
      labelOf: (v) => v == null ? '' : l10n.unitMillimetres(v),
      searchable: true,
      createErrorText: l10n.grinderBurrSizeInvalid,
      onCreate: (text) async {
        final match = RegExp(
          r'^(\d{1,4})\s*(mm)?$',
          caseSensitive: false,
        ).firstMatch(text.trim());
        final size = match == null ? null : int.parse(match.group(1)!);
        if (size == null || size < minBurrSizeMm || size > maxBurrSizeMm) {
          throw const FormatException('burr size out of range');
        }
        return size;
      },
    );
    if (picked == null || !mounted) return;
    setState(() => _burrSize = picked.value);
    _controller.markDirty();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final stepLabel = NumberFormat('0.##', locale).format;
    return NameFormPage(
      title: widget.grinder == null ? l10n.grinderNew : l10n.grinderEditTitle,
      nameLabel: l10n.fieldName,
      initialName: widget.grinder?.name,
      initialNotes: widget.grinder?.notes,
      withNotes: true,
      controller: _controller,
      onSave: _save,
      children: [
        ChipsField<BurrType>(
          label: l10n.grinderBurrType,
          options: BurrType.values,
          selected: {?_burrType},
          allowNone: true,
          labelOf: (t) => l10n.grinderBurrTypeName(t.name),
          onChanged: (t) {
            setState(() {
              _burrType = t.firstOrNull;
              _burrTouched = true;
              if (_burrType == BurrType.blade) _burrSize = null;
            });
            _controller.markDirty();
          },
        ),
        if (_burrType != BurrType.blade)
          PickerField(
            label: l10n.grinderBurrSize,
            value: _burrSize == null ? null : l10n.unitMillimetres(_burrSize!),
            onTap: () => _pickSize(l10n),
            onClear: () {
              setState(() => _burrSize = null);
              _controller.markDirty();
            },
          ),
        SectionHeader(l10n.grinderClicksTitle),
        FieldPair(
          NumberField(
            label: l10n.grinderClickMin,
            controller: _clickMin,
            decimals: 2,
            min: minClicks,
            max: maxClicks,
          ),
          NumberField(
            label: l10n.grinderClickMax,
            controller: _clickMax,
            decimals: 2,
            min: minClicks,
            max: maxClicks,
            extraValidator: (_) => _scaleError(l10n, clicks: true),
          ),
        ),
        ChipsField<double>(
          label: l10n.grinderClickStep,
          options: clickSteps,
          selected: {_step},
          labelOf: stepLabel,
          onChanged: (s) {
            setState(() => _step = s.first);
            _controller.markDirty();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.grinderDialReversed),
          subtitle: Text(l10n.grinderDialReversedHint),
          value: _reversed,
          onChanged: (v) {
            setState(() => _reversed = v);
            _controller.markDirty();
          },
        ),
        SectionHeader(l10n.grinderRpmTitle),
        Text(
          l10n.grinderRpmHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        FieldPair(
          NumberField(
            label: l10n.grinderRpmMin,
            controller: _rpmMin,
            min: minRpm,
            max: maxRpm,
            extraValidator: (_) =>
                _scaleError(l10n, clicks: false, only: _rpmMin),
          ),
          NumberField(
            label: l10n.grinderRpmMax,
            controller: _rpmMax,
            min: minRpm,
            max: maxRpm,
            extraValidator: (_) =>
                _scaleError(l10n, clicks: false, only: _rpmMax),
          ),
        ),
      ],
    );
  }
}
