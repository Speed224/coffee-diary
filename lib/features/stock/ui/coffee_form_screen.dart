import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_field.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/tokens.dart';
import '../data/coffees_providers.dart';
import '../data/coffees_repository.dart';
import 'widgets/lot_fields.dart';

/// Creates a coffee (with an optional first bag) or edits [coffeeId].
class CoffeeFormScreen extends ConsumerWidget {
  const CoffeeFormScreen({this.coffeeId, super.key});

  final String? coffeeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = coffeeId;
    if (id == null) return const _CoffeeForm();
    final view = ref.watch(coffeeViewProvider(id)).value;
    return view == null ? Scaffold(appBar: AppBar()) : _CoffeeForm(view: view);
  }
}

class _CoffeeForm extends ConsumerStatefulWidget {
  const _CoffeeForm({this.view});

  /// The coffee being edited, or null to create one.
  final CoffeeView? view;

  @override
  ConsumerState<_CoffeeForm> createState() => _CoffeeFormState();
}

class _CoffeeFormState extends ConsumerState<_CoffeeForm> {
  final _formKey = GlobalKey<FormState>();
  late final _roaster = TextEditingController(
    text: widget.view?.coffee.roaster,
  );
  late final _name = TextEditingController(text: widget.view?.coffee.name);
  late final _region = TextEditingController(text: widget.view?.coffee.region);
  late final _farm = TextEditingController(text: widget.view?.coffee.farm);
  late final _notes = TextEditingController(text: widget.view?.coffee.notes);
  late final _firstBag = widget.view == null ? LotFieldsController() : null;
  late final Map<CatalogKind, List<String>> _ids = {
    for (final kind in CatalogKind.values)
      kind: [
        for (final i in widget.view?.items[kind] ?? const <CatalogItem>[]) i.id,
      ],
  };
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _firstBag?.addListener(_markDirty);
  }

  @override
  void dispose() {
    for (final c in [_roaster, _name, _region, _farm, _notes]) {
      c.dispose();
    }
    _firstBag?.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final repo = ref.read(coffeesRepositoryProvider);
    final draft = CoffeeDraft(
      name: _name.text,
      roaster: _roaster.text,
      region: _region.text,
      farm: _farm.text,
      notes: _notes.text,
      itemIds: _ids,
    );
    setState(() => _saving = true);
    try {
      final id = widget.view?.coffee.id;
      if (id == null) {
        final created = await repo.create(
          draft,
          firstLot: _firstBag?.toDraft(),
        );
        if (!mounted) return;
        setState(() => _dirty = false);
        unawaited(router.pushReplacement(AppRoutes.coffee(created)));
      } else {
        await repo.update(id, draft);
        if (!mounted) return;
        setState(() => _dirty = false);
        router.pop();
      }
    } on Exception {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.commonSaveError)));
    }
  }

  Future<void> _confirmDiscard() async {
    final l10n = context.l10n;
    final discard = await showConfirmDialog(
      context: context,
      title: l10n.commonDiscardTitle,
      confirmLabel: l10n.commonDiscard,
      cancelLabel: l10n.commonKeepEditing,
    );
    if (discard && mounted) context.pop();
  }

  Widget _catalog(CatalogKind kind) => CatalogField(
    kind: kind,
    selectedIds: _ids[kind]!,
    onChanged: (ids) => setState(() {
      _ids[kind] = ids;
      _dirty = true;
    }),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editing = widget.view != null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l10n.coffeeEditTitle : l10n.coffeeNew),
        ),
        body: Form(
          key: _formKey,
          onChanged: _markDirty,
          child: ListView(
            padding: const EdgeInsets.all(Spacing.m),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Spacing.m,
                children: [
                  TextFormField(
                    controller: _roaster,
                    decoration: InputDecoration(labelText: l10n.fieldRoaster),
                    textCapitalization: TextCapitalization.words,
                  ),
                  TextFormField(
                    controller: _name,
                    decoration: InputDecoration(labelText: l10n.fieldName),
                    textCapitalization: TextCapitalization.words,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? l10n.validationRequired
                        : null,
                  ),
                  for (final kind in CatalogKind.values) _catalog(kind),
                  TextFormField(
                    controller: _region,
                    decoration: InputDecoration(labelText: l10n.fieldRegion),
                    textCapitalization: TextCapitalization.words,
                  ),
                  TextFormField(
                    controller: _farm,
                    decoration: InputDecoration(labelText: l10n.fieldFarm),
                    textCapitalization: TextCapitalization.words,
                  ),
                  TextFormField(
                    controller: _notes,
                    decoration: InputDecoration(labelText: l10n.fieldNotes),
                    minLines: 2,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ],
              ),
              if (_firstBag != null) ...[
                SectionHeader(l10n.coffeeFirstBag),
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.m),
                  child: Text(l10n.coffeeFirstBagHint),
                ),
                LotFields(controller: _firstBag, weightRequired: false),
              ],
            ],
          ),
        ),
        bottomNavigationBar: HandedActionArea(
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.commonSave),
          ),
        ),
      ),
    );
  }
}
