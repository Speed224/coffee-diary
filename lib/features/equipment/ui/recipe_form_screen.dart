import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_values.dart';
import '../../../core/equipment/brew_values_fields.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_field.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/recipes_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/form_page.dart';

/// Creates a recipe (optionally on [methodId]), or edits recipe [recipeId].
class RecipeFormScreen extends ConsumerWidget {
  const RecipeFormScreen({this.recipeId, this.methodId, super.key});

  final String? recipeId;
  final String? methodId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = recipeId;
    final methods = ref.watch(brewMethodsProvider).value;
    final recipe = id == null ? null : ref.watch(recipeProvider(id)).value;
    if (methods == null || methods.isEmpty || (id != null && recipe == null)) {
      return Scaffold(appBar: AppBar());
    }
    final sorted = sortMethods(methods, l10n);
    final firstActive = sorted.where((m) => !m.archived).firstOrNull;
    final requested = methodId;
    final known = requested != null && methods.any((m) => m.id == requested);
    return _RecipeForm(
      recipe: recipe,
      initialMethodId:
          recipe?.methodId ??
          (known ? requested : (firstActive ?? sorted.first).id),
    );
  }
}

class _RecipeForm extends ConsumerStatefulWidget {
  const _RecipeForm({required this.initialMethodId, this.recipe});

  /// The recipe being edited, or null to create one.
  final Recipe? recipe;

  final String initialMethodId;

  @override
  ConsumerState<_RecipeForm> createState() => _RecipeFormState();
}

class _RecipeFormState extends ConsumerState<_RecipeForm> {
  final _page = FormPageController();
  late final _name = TextEditingController(text: widget.recipe?.name);
  late final _notes = TextEditingController(text: widget.recipe?.notes);
  // Created once in didChangeDependencies, where the locale is available.
  BrewValuesController? _valuesOrNull;
  BrewValuesController get _values => _valuesOrNull!;
  late String _methodId = widget.initialMethodId;
  late String? _grinderId = widget.recipe?.grinderId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _valuesOrNull ??= BrewValuesController(
      locale: Localizations.localeOf(context).toString(),
      initial: widget.recipe?.values ?? const BrewValues(),
    )..addListener(_grinderChanged);
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _valuesOrNull?.dispose();
    super.dispose();
  }

  /// The grinder picker is not a form field, so flag its edits here.
  void _grinderChanged() {
    if (_values.grinderId == _grinderId) return;
    _grinderId = _values.grinderId;
    _page.markDirty();
  }

  Future<void> _save() async {
    final draft = RecipeDraft(
      methodId: _methodId,
      name: _name.text.trim(),
      values: _values.toValues(),
      notes: _notes.text,
    );
    final repo = ref.read(recipesRepositoryProvider);
    final recipe = widget.recipe;
    if (recipe == null) {
      await repo.create(draft);
    } else {
      await repo.update(recipe.id, draft);
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final method = methods.where((m) => m.id == _methodId).firstOrNull;
    return FormPage(
      title: widget.recipe == null ? l10n.recipeNew : l10n.recipeEditTitle,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      children: [
        MethodField(
          selectedId: _methodId,
          onChanged: (id) {
            if (id == _methodId) return;
            setState(() => _methodId = id);
            _page.markDirty();
          },
        ),
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) =>
              (v ?? '').trim().isEmpty ? l10n.validationRequired : null,
          decoration: InputDecoration(labelText: l10n.fieldName),
        ),
        if (method != null)
          BrewValuesFields(method: method, controller: _values),
        TextFormField(
          controller: _notes,
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(labelText: l10n.fieldNotes),
        ),
      ],
    );
  }
}
