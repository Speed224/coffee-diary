import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_field.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/section_header.dart';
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
  final _page = FormPageController();
  late final _roaster = TextEditingController(
    text: widget.view?.coffee.roaster,
  );
  late final _name = TextEditingController(text: widget.view?.coffee.name);
  late final _region = TextEditingController(text: widget.view?.coffee.region);
  late final _farm = TextEditingController(text: widget.view?.coffee.farm);
  late final _notes = TextEditingController(text: widget.view?.coffee.notes);
  LotFieldsController? _firstBag;
  late final Map<CatalogKind, List<String>> _ids = {
    for (final kind in CatalogKind.values)
      kind: [
        for (final i in widget.view?.items[kind] ?? const <CatalogItem>[]) i.id,
      ],
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Needs the locale for the price text, so it cannot be built in initState.
    if (widget.view == null && _firstBag == null) {
      _firstBag = LotFieldsController(
        locale: Localizations.localeOf(context).toString(),
      )..addListener(_page.markDirty);
    }
  }

  @override
  void dispose() {
    for (final c in [_roaster, _name, _region, _farm, _notes]) {
      c.dispose();
    }
    _firstBag?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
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
    final id = widget.view?.coffee.id;
    if (id == null) {
      final created = await repo.create(draft, firstLot: _firstBag?.toDraft());
      if (!mounted) return;
      unawaited(router.pushReplacement(AppRoutes.coffee(created)));
    } else {
      await repo.update(id, draft);
      if (!mounted) return;
      router.pop();
    }
  }

  Widget _catalog(CatalogKind kind) => CatalogField(
    kind: kind,
    selectedIds: _ids[kind]!,
    onChanged: (ids) {
      setState(() => _ids[kind] = ids);
      _page.markDirty();
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editing = widget.view != null;
    return FormPage(
      title: editing ? l10n.coffeeEditTitle : l10n.coffeeNew,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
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
          validator: (v) =>
              (v ?? '').trim().isEmpty ? l10n.validationRequired : null,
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
        if (_firstBag case final firstBag?) ...[
          SectionHeader(l10n.coffeeFirstBag),
          Text(l10n.coffeeFirstBagHint),
          LotFields(controller: firstBag, weightRequired: false),
        ],
      ],
    );
  }
}
