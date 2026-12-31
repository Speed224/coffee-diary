import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/brew_style.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_icon.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/methods_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/waiting_page.dart';
import 'method_icon_field.dart';

/// Creates a custom method, or edits method [methodId] (built-in or custom).
class MethodFormScreen extends ConsumerWidget {
  const MethodFormScreen({this.methodId, super.key});

  final String? methodId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = methodId;
    if (id == null) return const _MethodForm();
    final state = ref.watch(brewMethodProvider(id));
    final method = state.value;
    return method == null
        ? WaitingPage(of: [state])
        : _MethodForm(method: method);
  }
}

class _MethodForm extends ConsumerStatefulWidget {
  const _MethodForm({this.method});

  /// The method being edited, or null to create a custom one.
  final BrewMethod? method;

  @override
  ConsumerState<_MethodForm> createState() => _MethodFormState();
}

class _MethodFormState extends ConsumerState<_MethodForm> {
  final _page = FormPageController();
  late final _name = TextEditingController(text: widget.method?.name);
  late final MethodDraft _start = widget.method == null
      ? MethodDraft.initial
      : MethodDraft.of(widget.method!);
  late MethodIconValue _icon = _start.icon;
  late Set<BrewField> _fields = {..._start.fields, ...BrewField.alwaysOnFields};
  late RatioBasis _basis = _start.ratioBasis;
  late BrewStyle? _style = _start.style;
  bool _styleTouched = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) {
    setState(change);
    _page.markDirty();
  }

  Future<void> _save() async {
    final draft = MethodDraft(
      name: _name.text.trim(),
      icon: _icon,
      fields: _fields,
      ratioBasis: _basis,
      style: _style,
      keepBrewStyle: _styleTouched ? null : widget.method?.brewStyle,
    );
    final repo = ref.read(methodsRepositoryProvider);
    final method = widget.method;
    if (method == null) {
      await repo.create(draft);
    } else {
      await repo.update(method.id, draft);
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final method = widget.method;
    final custom = method == null || !method.isBuiltIn;
    final both =
        _fields.contains(BrewField.water) &&
        _fields.contains(BrewField.beverage);
    String field(BrewField f) => brewFieldLabel(l10n, f);
    return FormPage(
      title: method == null ? l10n.methodNew : methodLabel(l10n, method),
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      children: [
        if (custom)
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (v) =>
                (v ?? '').trim().isEmpty ? l10n.validationRequired : null,
            decoration: InputDecoration(labelText: l10n.fieldName),
          ),
        MethodIconField(value: _icon, onChanged: (v) => _edit(() => _icon = v)),
        ChipsField<BrewField>(
          label: l10n.methodFields,
          options: [
            for (final f in BrewField.values)
              if (!f.isTimer) f,
          ],
          selected: _fields,
          multiple: true,
          locked: BrewField.alwaysOnFields,
          helperText: l10n.methodDoseAlwaysOn,
          labelOf: field,
          onChanged: (s) => _edit(() => _fields = s),
        ),
        ChipsField<BrewField>(
          label: l10n.methodTimer,
          options: [
            for (final f in BrewField.values)
              if (f.isTimer) f,
          ],
          selected: _fields,
          multiple: true,
          labelOf: field,
          onChanged: (s) => _edit(() => _fields = s),
        ),
        if (both)
          ChipsField<RatioBasis>(
            label: l10n.methodRatioBasis,
            options: RatioBasis.values,
            selected: {effectiveRatioBasis(_fields, _basis)},
            labelOf: (b) => field(b.field),
            onChanged: (s) => _edit(() => _basis = s.first),
          ),
        ChipsField<BrewStyle?>(
          label: l10n.methodStyleLabel,
          options: const [null, ...BrewStyle.values],
          selected: {_style},
          helperText: l10n.methodStyleHelp,
          labelOf: (s) => l10n.methodStyleOption(s?.name ?? ''),
          onChanged: (s) => _edit(() {
            _style = s.firstOrNull;
            _styleTouched = true;
          }),
        ),
      ],
    );
  }
}
