import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/grinder_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/maintenance/maintenance_math.dart';
import '../../../core/maintenance/maintenance_providers.dart';
import '../../../core/maintenance/maintenance_repository.dart';
import '../../../core/maintenance/maintenance_rules.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/date_field.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/number_field.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/numbers.dart';

/// How a maintenance item repeats.
enum MaintenanceKind {
  /// Every N days.
  days,

  /// Every N kilograms ground on a grinder.
  kg,
}

/// Creates a maintenance item, or edits item [itemId] (ADR-0057).
class MaintenanceFormScreen extends ConsumerWidget {
  const MaintenanceFormScreen({this.itemId, super.key});

  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = itemId;
    final state = id == null ? null : ref.watch(maintenanceStatusesProvider);
    final item = state?.value?.where((s) => s.item.id == id).firstOrNull?.item;
    if (id != null) {
      // Deleted while the form is open: leave like the brew screens.
      ref.listen(maintenanceStatusesProvider, (_, next) {
        final list = next.value;
        if (list != null && !list.any((s) => s.item.id == id)) {
          leaveMissing(context);
        }
      });
    }
    if (id != null && item == null) return WaitingPage(of: [?state]);
    return _MaintenanceForm(item: item);
  }
}

class _MaintenanceForm extends ConsumerStatefulWidget {
  const _MaintenanceForm({required this.item});

  final MaintenanceItem? item;

  @override
  ConsumerState<_MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends ConsumerState<_MaintenanceForm> {
  final _controller = FormPageController();
  late final _amount = TextEditingController(text: _initialAmount());
  late MaintenanceKind _kind = widget.item?.intervalGrams != null
      ? MaintenanceKind.kg
      : MaintenanceKind.days;
  late String? _grinderId = widget.item?.grinderId;
  late final DateTime _initialDay = calendarDateUtc(
    (widget.item?.lastDoneAt ?? DateTime.now()).toLocal(),
  );
  late DateTime _day = _initialDay;

  String _initialAmount() {
    final item = widget.item;
    if (item == null) return '';
    final grams = item.intervalGrams;
    if (grams != null) {
      return formatFieldDecimal(
        Localizations.localeOf(context).toString(),
        grams / 1000,
      );
    }
    return '${item.intervalDays}';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(String name, String? notes) async {
    final amount = parseDecimal(_amount.text);
    final isKg = _kind == MaintenanceKind.kg;
    final stored = widget.item;
    final unchangedDay = stored != null && _day == _initialDay;
    final draft = MaintenanceDraft(
      name: name,
      grinderId: _grinderId,
      intervalDays: isKg ? null : amount?.round(),
      intervalGrams: isKg && amount != null ? (amount * 1000).round() : null,
      lastDoneAt: unchangedDay
          ? stored.lastDoneAt
          : lastDoneFromDay(_day, DateTime.now()),
    );
    // Read before awaiting: asked for once an item is saved (BT25).
    final scheduler = ref.read(reminderSchedulerProvider);
    final askPermission = ref.read(settingsProvider).notifications;
    final repo = ref.read(maintenanceRepositoryProvider);
    if (stored == null) {
      await repo.insert(draft);
    } else {
      await repo.update(stored.id, draft);
    }
    // Not awaited: the system prompt must not delay closing the form.
    if (askPermission) unawaited(scheduler.request());
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isKg = _kind == MaintenanceKind.kg;
    return NameFormPage(
      title: widget.item == null
          ? l10n.maintenanceNew
          : l10n.maintenanceEditTitle,
      nameLabel: l10n.fieldName,
      nameHint: l10n.maintenanceNameHint,
      maxNameLength: maxMaintenanceNameLength,
      initialName: widget.item?.name,
      controller: _controller,
      onSave: _save,
      children: [
        ChipsField<MaintenanceKind>(
          label: l10n.maintenanceEvery,
          options: MaintenanceKind.values,
          selected: {_kind},
          labelOf: (k) => l10n.maintenanceKind(k.name),
          onChanged: (k) {
            setState(() {
              _kind = k.first;
              _amount.clear();
            });
            _controller.markDirty();
          },
        ),
        NumberField(
          // A new field per kind: its limits and unit differ.
          key: ValueKey('amount-${_kind.name}'),
          label: l10n.maintenanceEvery,
          controller: _amount,
          required: true,
          decimals: isKg ? 1 : 0,
          min: isKg ? minMaintenanceGrams / 1000 : 1,
          max: isKg ? maxMaintenanceGrams / 1000 : maxMaintenanceDays,
          suffixText: isKg ? l10n.unitKgSuffix : l10n.maintenanceDaysSuffix,
        ),
        FormField<String?>(
          // A new field per kind, so a shown error goes with the kind.
          key: ValueKey('grinder-${_kind.name}'),
          initialValue: _grinderId,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          // Grams come from the brews of a grinder.
          validator: (_) => isKg && _grinderId == null
              ? l10n.maintenanceGrinderRequired
              : null,
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GrinderField(
                selectedId: _grinderId,
                onChanged: (id) {
                  setState(() => _grinderId = id);
                  state.didChange(id);
                  _controller.markDirty();
                },
              ),
              if (state.errorText != null)
                Padding(
                  padding: const EdgeInsets.only(
                    top: Spacing.xs,
                    left: Spacing.m,
                  ),
                  child: Text(
                    state.errorText!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        DateField(
          label: l10n.maintenanceLastDone,
          value: _day,
          // Cleared means today again: a done date is always set.
          onChanged: (d) {
            setState(() => _day = d ?? calendarDateUtc(DateTime.now()));
            _controller.markDirty();
          },
        ),
      ],
    );
  }
}
