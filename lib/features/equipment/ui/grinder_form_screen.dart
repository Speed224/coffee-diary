import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grind_scale.dart';
import '../../../core/equipment/grinders_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/number_field.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/numbers.dart';

/// Creates a grinder, or edits grinder [grinderId].
class GrinderFormScreen extends ConsumerWidget {
  const GrinderFormScreen({this.grinderId, super.key});

  final String? grinderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = grinderId;
    final grinder = id == null ? null : ref.watch(grinderProvider(id)).value;
    if (id != null && grinder == null) return Scaffold(appBar: AppBar());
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

  /// Both-or-neither, then max above min (shared by clicks and RPM).
  String? _pairError(
    AppLocalizations l10n,
    TextEditingController min,
    TextEditingController max,
  ) {
    if (_blank(min) != _blank(max)) return l10n.grinderRangeBoth;
    final lo = parseDecimal(min.text), hi = parseDecimal(max.text);
    if (lo != null && hi != null && hi <= lo) return l10n.grinderRangeOrder;
    return null;
  }

  String? _clickMaxError(AppLocalizations l10n) {
    final pair = _pairError(l10n, _clickMin, _clickMax);
    if (pair != null) return pair;
    final lo = parseDecimal(_clickMin.text), hi = parseDecimal(_clickMax.text);
    if (lo == null || hi == null) return null;
    final steps = (hi - lo) / _step;
    if ((steps - steps.round()).abs() > 1e-6) {
      return l10n.grinderRangeSteps(_step);
    }
    return steps.round() > maxClickSteps ? l10n.grinderRangeTooMany : null;
  }

  String? _multiple(AppLocalizations l10n, String text) {
    final v = parseDecimal(text);
    return v != null && v.round() % rpmStep != 0
        ? l10n.grinderRpmMultiple
        : null;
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final stepLabel = NumberFormat('0.##', locale).format;
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Spacing.m,
      children: [
        Expanded(child: a),
        Expanded(child: b),
      ],
    );
    return NameFormPage(
      title: widget.grinder == null ? l10n.grinderNew : l10n.grinderEditTitle,
      nameLabel: l10n.fieldName,
      initialName: widget.grinder?.name,
      initialNotes: widget.grinder?.notes,
      withNotes: true,
      controller: _controller,
      onSave: _save,
      children: [
        SectionHeader(l10n.grinderClicksTitle),
        pair(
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
            extraValidator: (_) => _clickMaxError(l10n),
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
        SectionHeader(l10n.grinderRpmTitle),
        Text(
          l10n.grinderRpmHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        pair(
          NumberField(
            label: l10n.grinderRpmMin,
            controller: _rpmMin,
            min: minRpm,
            max: maxRpm,
            extraValidator: (t) => _multiple(l10n, t),
          ),
          NumberField(
            label: l10n.grinderRpmMax,
            controller: _rpmMax,
            min: minRpm,
            max: maxRpm,
            extraValidator: (t) =>
                _pairError(l10n, _rpmMin, _rpmMax) ?? _multiple(l10n, t),
          ),
        ),
      ],
    );
  }
}
