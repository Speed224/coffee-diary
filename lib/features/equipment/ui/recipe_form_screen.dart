import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brew/recipe_plan.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/brew_values.dart';
import '../../../core/equipment/brew_values_fields.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_field.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/recipes_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import 'recipe_plan_controller.dart';
import 'recipe_pour_plan.dart';
import 'recipe_steps_editor.dart';

/// Creates a recipe (optionally on [methodId]), or edits recipe [recipeId].
class RecipeFormScreen extends ConsumerWidget {
  const RecipeFormScreen({this.recipeId, this.methodId, super.key});

  final String? recipeId;
  final String? methodId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = recipeId;
    final methodsState = ref.watch(brewMethodsProvider);
    final methods = methodsState.value;
    final recipeState = id == null ? null : ref.watch(recipeProvider(id));
    final recipe = recipeState?.value;
    if (methods == null || methods.isEmpty || (id != null && recipe == null)) {
      return WaitingPage(of: [methodsState, ?recipeState]);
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
  RecipePlanController? _planOrNull;
  RecipePlanController get _plan => _planOrNull!;
  late String _methodId = widget.initialMethodId;
  late String? _grinderId = widget.recipe?.grinderId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_valuesOrNull != null) return;
    final locale = Localizations.localeOf(context).toString();
    _valuesOrNull = BrewValuesController(
      locale: locale,
      initial: widget.recipe?.values ?? const BrewValues(),
    )..addListener(_grinderChanged);
    _planOrNull = RecipePlanController(locale: locale)
      ..load(widget.recipe?.plan ?? const RecipePlan());
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _valuesOrNull?.dispose();
    _planOrNull?.dispose();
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
      plan: _plan.toPlan(),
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

  void _setGuided(bool on) {
    _plan.setGuided(on);
    _page.markDirty();
  }

  /// The Guided recipe switch and the plan section of its mode.
  Widget _planSection(AppLocalizations l10n, BrewMethod method) {
    _plan.fields = method.fields;
    return ListenableBuilder(
      listenable: _plan,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.m,
        children: [
          // By hand, not a SwitchListTile: the "?" must stay its own node
          // for screen readers; only the label is merged into the switch.
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _setGuided(!_plan.guided),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Sizes.minTouch,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ExcludeSemantics(child: Text(l10n.recipeGuided)),
                    ),
                  ),
                ),
              ),
              HelpButton(
                tooltip: l10n.helpMoreInfo,
                onPressed: () => showSafeSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => HelpSheet(
                    title: l10n.recipeGuided,
                    children: [Text(l10n.recipeGuidedHelp)],
                  ),
                ),
              ),
              Semantics(
                label: l10n.recipeGuided,
                child: Switch(value: _plan.guided, onChanged: _setGuided),
              ),
            ],
          ),
          if (_plan.guided)
            RecipeStepsEditor(
              controller: _plan,
              hasPours: method.hasPours,
              onEdited: _page.markDirty,
            )
          else if (method.hasBloom || method.hasPours)
            RecipePourPlan(
              controller: _plan,
              bloom: method.hasBloom,
              pours: method.hasPours,
              onEdited: _page.markDirty,
            ),
        ],
      ),
    );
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
        if (method != null) _planSection(l10n, method),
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
