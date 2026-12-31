import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_field.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/photos/photo_flow.dart';
import '../../../core/photos/photo_providers.dart';
import '../../../core/photos/photo_store.dart';
import '../../../core/platform/photo_capture.dart';
import '../../../core/stock/label_color.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/label_swatch_dot.dart';
import '../../../core/ui/photo_field.dart';
import '../../../core/ui/picker_field.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/waiting_page.dart';
import '../../scan/data/scan_models.dart';
import '../data/coffees_providers.dart';
import '../data/coffees_repository.dart';
import 'coffee_origins_controller.dart';
import 'widgets/coffee_origins_section.dart';
import 'widgets/lot_fields.dart';

enum _PhotoAction { view, take, choose, read, remove }

/// Creates a coffee (with an optional first bag) or edits [coffeeId].
///
/// With [startWith] (a new coffee) the form opens straight into that photo
/// source, as the Stock camera button does.
class CoffeeFormScreen extends ConsumerWidget {
  const CoffeeFormScreen({this.coffeeId, this.startWith, super.key});

  final String? coffeeId;

  /// Capture to start right away; ignored when editing.
  final PhotoSource? startWith;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = coffeeId;
    if (id == null) return _CoffeeForm(startWith: startWith);
    final state = ref.watch(coffeeViewProvider(id));
    final view = state.value;
    return view == null ? WaitingPage(of: [state]) : _CoffeeForm(view: view);
  }
}

class _CoffeeForm extends ConsumerStatefulWidget {
  const _CoffeeForm({this.view, this.startWith});

  /// The coffee being edited, or null to create one.
  final CoffeeView? view;

  /// Photo source to open at once (new coffee only).
  final PhotoSource? startWith;

  @override
  ConsumerState<_CoffeeForm> createState() => _CoffeeFormState();
}

class _CoffeeFormState extends ConsumerState<_CoffeeForm> {
  final _page = FormPageController();
  late final _roaster = TextEditingController(
    text: widget.view?.coffee.roaster,
  );
  late final _name = TextEditingController(text: widget.view?.coffee.name);
  late final _farm = TextEditingController(text: widget.view?.coffee.farm);
  late final _origins = CoffeeOriginsController(
    widget.view?.origins ?? const [],
    onChoice: _page.markDirty,
  );
  late final _notes = TextEditingController(text: widget.view?.coffee.notes);
  LotFieldsController? _firstBag;
  late final PhotoStore _store = ref.read(photoStoreProvider);
  late String? _photo = widget.view?.coffee.photoPath;

  /// The chosen label colour (null = Automatic).
  late LabelColor? _labelColor = LabelColor.tryParse(
    widget.view?.coffee.labelColor,
  );

  /// Kept as stored until the user picks: an unknown name (newer palette)
  /// shows as Automatic but must survive an edit (spec 5.5).
  bool _labelColorPicked = false;

  /// Photo paths created in this session (deleted unless saved).
  final Set<String> _taken = {};

  /// The raw capture of the last photo (read by the label, then deleted).
  File? _original;
  bool _saved = false;
  // The coffee's own kinds (roast level, flavours); the origin kinds live in
  // the origin blocks.
  late Map<CatalogKind, List<String>> _ids = {
    for (final kind in CatalogKind.values)
      if (!kind.perOrigin)
        kind: [
          for (final i in widget.view?.items[kind] ?? const <CatalogItem>[])
            i.id,
        ],
  };

  @override
  void initState() {
    super.initState();
    final source = widget.startWith;
    if (source != null && widget.view == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_addPhoto(source, startedHere: true));
      });
    }
  }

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
    for (final c in [_roaster, _name, _farm, _notes]) {
      c.dispose();
    }
    _origins.dispose();
    _firstBag?.dispose();
    if (!_saved) {
      for (final path in _taken) {
        unawaited(_store.delete(path));
      }
    }
    unawaited(deleteCapture(_original));
    super.dispose();
  }

  /// Fields that already have a value (the review does not preselect them).
  Set<ScanField> get _filled {
    final texts = {
      ScanField.roaster: _roaster,
      ScanField.name: _name,
      ScanField.region: _origins.blocks.first.region,
      ScanField.farm: _farm,
    };
    final first = _origins.blocks.first;
    return {
      for (final f in ScanField.values)
        if (f.kind == null
            ? texts[f]!.text.trim().isNotEmpty
            : f.kind!.perOrigin
            ? first.idsOf(f.kind!).isNotEmpty
            : _ids[f.kind]!.isNotEmpty)
          f,
    };
  }

  /// Drops a photo made in this session that nothing will reference.
  void _forget(String? path) {
    if (path != null && _taken.remove(path)) unawaited(_store.delete(path));
  }

  Future<void> _addPhoto(
    PhotoSource? source, {
    bool startedHere = false,
  }) async {
    final taken = await takePhoto(context, ref, source: source);
    if (!mounted) {
      await deleteCapture(taken?.original);
      final orphan = taken?.photoPath;
      if (orphan != null) unawaited(_store.delete(orphan));
      return;
    }
    if (taken == null) {
      // The Stock camera button opened an empty form: back out with it.
      if (startedHere && !_page.dirty) context.pop();
      return;
    }
    final path = taken.photoPath!;
    final previous = _original;
    setState(() {
      _forget(_photo);
      _photo = path;
      _taken.add(path);
      _original = taken.original;
    });
    unawaited(deleteCapture(previous));
    _page.markDirty();
    if (widget.view == null) await _readLabel();
  }

  /// First-bag fields that already have a value.
  Set<BagFact> get _bagFilled {
    final bag = _firstBag;
    if (bag == null) return const {};
    return {
      if (bag.roastDate != null) BagFact.roastDate,
      if (bag.weight.text.trim().isNotEmpty) BagFact.weight,
      if (bag.price.text.trim().isNotEmpty) BagFact.price,
    };
  }

  Future<void> _readLabel() async {
    final photo = _photo;
    if (photo == null) return;
    final outcome = await context.push<ScanOutcome>(
      AppRoutes.scan,
      extra: ScanRequest(
        images: [_original?.path ?? _store.fileOf(photo).path],
        filled: _filled,
        newCoffee: widget.view == null,
        bagFilled: _bagFilled,
        altitudeFilled: _origins.blocks.first.altitude.value != null,
      ),
    );
    if (!mounted) return;
    switch (outcome) {
      case null:
        return;
      case ScanAddBag():
        _addBagInstead(outcome);
      case CoffeePrefill():
        _fill(outcome);
    }
  }

  /// The label is a coffee the user has: this form gives way to its bag
  /// form, handing over the photo if it is to be kept.
  void _addBagInstead(ScanAddBag outcome) {
    final photo = _photo;
    final handed = outcome.usePhoto && photo != null && _taken.remove(photo);
    unawaited(
      GoRouter.of(context).pushReplacement(
        AppRoutes.lotNew(outcome.coffeeId),
        extra: outcome.withPhoto(handed ? photo : null),
      ),
    );
  }

  void _fill(CoffeePrefill prefill) {
    _firstBag?.prefill(
      weightGrams: prefill.bag.weightGrams,
      roastDate: prefill.bag.roastDate,
      price: prefill.bag.price,
    );
    setState(() {
      for (final e in prefill.texts.entries) {
        switch (e.key) {
          case ScanField.roaster:
            _roaster.text = e.value;
          case ScanField.name:
            _name.text = e.value;
          case ScanField.region:
            _origins.blocks.first.region.text = e.value;
          case ScanField.farm:
            _farm.text = e.value;
          default:
            break;
        }
      }
      if (prefill.altitude case final altitude?) {
        _origins.blocks.first.altitude.value = altitude;
      }
      // The review fills the first origin block (RB19).
      final first = _origins.blocks.first;
      final merged = mergeItemIds({
        for (final kind in CatalogKind.values)
          kind: kind.perOrigin ? first.idsOf(kind) : _ids[kind] ?? const [],
      }, prefill);
      for (final kind in originKinds) {
        first.setIds(kind, merged[kind] ?? const []);
      }
      _ids = {
        for (final e in merged.entries)
          if (!e.key.perOrigin) e.key: e.value,
      };
      _notes.text = appendNotes(_notes.text, prefill.notes);
    });
    _page.markDirty();
  }

  Future<void> _photoTapped() async {
    if (_photo == null) {
      await _addPhoto(null);
      return;
    }
    final l10n = context.l10n;
    final picked = await showPickSheet<_PhotoAction>(
      context: context,
      title: l10n.photoSourceTitle,
      options: _PhotoAction.values,
      labelOf: (a) => switch (a) {
        _PhotoAction.view => l10n.photoView,
        _PhotoAction.take => l10n.photoTake,
        _PhotoAction.choose => l10n.photoChoose,
        _PhotoAction.read => l10n.photoReadLabel,
        _PhotoAction.remove => l10n.photoRemove,
      },
      leadingOf: (a) => Icon(switch (a) {
        _PhotoAction.view => Icons.fullscreen,
        _PhotoAction.take => Icons.photo_camera_outlined,
        _PhotoAction.choose => Icons.photo_library_outlined,
        _PhotoAction.read => Icons.document_scanner_outlined,
        _PhotoAction.remove => Icons.delete_outline,
      }),
    );
    if (picked == null || !mounted) return;
    switch (picked.value) {
      case _PhotoAction.view:
        unawaited(
          context.push(AppRoutes.photo, extra: _store.fileOf(_photo!).path),
        );
      case _PhotoAction.take:
        await _addPhoto(PhotoSource.camera);
      case _PhotoAction.choose:
        await _addPhoto(PhotoSource.gallery);
      case _PhotoAction.read:
        await _readLabel();
      case _PhotoAction.remove:
        setState(() {
          _forget(_photo);
          _photo = null;
        });
        _page.markDirty();
    }
  }

  Future<void> _save() async {
    final router = GoRouter.of(context);
    final repo = ref.read(coffeesRepositoryProvider);
    final draft = CoffeeDraft(
      name: _name.text,
      roaster: _roaster.text,
      farm: _farm.text,
      notes: _notes.text,
      photoPath: _photo,
      labelColor: _labelColorPicked
          ? _labelColor?.name
          : widget.view?.coffee.labelColor,
      itemIds: _ids,
      origins: _origins.drafts,
    );
    final id = widget.view?.coffee.id;
    if (id == null) {
      final created = await repo.create(draft, firstLot: _firstBag?.toDraft());
      _saved = true;
      if (!mounted) return;
      unawaited(router.pushReplacement(AppRoutes.coffee(created)));
    } else {
      await repo.update(id, draft);
      _saved = true;
      if (!mounted) return;
      router.pop();
    }
  }

  Future<void> _pickLabelColor() async {
    final l10n = context.l10n;
    final picked = await showChoiceSheet<LabelColor?>(
      context: context,
      title: l10n.labelColorField,
      options: [null, ...LabelColor.values],
      selected: _labelColor,
      labelOf: (c) => c == null
          ? l10n.labelColorAuto(_autoName(l10n))
          : l10n.labelColorName(c.name),
      leadingOf: (c) => LabelSwatchDot(color: c ?? _auto),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _labelColor = picked.value;
      _labelColorPicked = true;
    });
    _page.markDirty();
  }

  LabelColor get _auto => defaultLabelColor(_name.text, _roaster.text);

  String _autoName(AppLocalizations l10n) => l10n.labelColorName(_auto.name);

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
        PhotoField(
          file: _photo == null ? null : _store.fileOf(_photo!),
          addLabel: l10n.photoAdd,
          semanticLabel: l10n.photoSemantic,
          onTap: _photoTapped,
        ),
        ListenableBuilder(
          listenable: Listenable.merge([_name, _roaster]),
          builder: (context, _) => PickerField(
            label: l10n.labelColorField,
            value: _labelColor == null
                ? l10n.labelColorAuto(_autoName(l10n))
                : l10n.labelColorName(_labelColor!.name),
            prefix: LabelSwatchDot(color: _labelColor ?? _auto),
            onTap: _pickLabelColor,
          ),
        ),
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
        CoffeeOriginsSection(controller: _origins, onChanged: _page.markDirty),
        for (final kind in CatalogKind.values)
          if (!kind.perOrigin) _catalog(kind),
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
