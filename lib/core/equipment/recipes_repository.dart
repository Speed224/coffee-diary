import 'package:drift/drift.dart';

import '../brew/recipe_plan.dart';
import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'brew_values.dart';

/// Form values of a recipe (immutable); validated by the repository.
class RecipeDraft {
  /// Creates a draft.
  const RecipeDraft({
    required this.methodId,
    required this.name,
    required this.values,
    this.notes,
    this.plan = const RecipePlan(),
  });

  /// The method the recipe belongs to.
  final String methodId;

  /// Display name (required).
  final String name;

  /// The brew values; those the method does not show are dropped.
  final BrewValues values;

  /// Free notes; blank is stored as null.
  final String? notes;

  /// The plan (ADR-0049); water steps the method lacks are dropped.
  final RecipePlan plan;
}

/// Reads and writes recipes.
class RecipesRepository {
  /// Creates a repository; [now] is injectable for tests.
  RecipesRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Streams every recipe (unsorted).
  Stream<List<Recipe>> watchAll() => _db.select(_db.recipes).watch();

  /// Streams one recipe, or null when it does not exist.
  Stream<Recipe?> watch(String id) => (_db.select(
    _db.recipes,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  /// Validates [draft] against its method; returns name, checked values
  /// and plan.
  Future<(String, BrewValues, RecipePlan)> _checked(RecipeDraft draft) async {
    final name = requireName(draft.name);
    final method = await (_db.select(
      _db.brewMethods,
    )..where((t) => t.id.equals(draft.methodId))).getSingleOrNull();
    if (method == null) throw const NotFoundException();
    final trimmed = RecipePlan([
      for (final s in draft.plan.steps)
        s.text == null
            ? s
            : RecipeStep(
                s.kind,
                startMs: s.startMs,
                endMs: s.endMs,
                grams: s.grams,
                text: s.text!.trim(),
              ),
    ]);
    final plan = checkRecipePlan(trimmed.only(method.fields));
    return (name, checkBrewValues(draft.values.only(method.fields)), plan);
  }

  /// The stored form of a plan: null when nothing is planned.
  static List<RecipeStep>? _steps(RecipePlan p) => p.isEmpty ? null : p.steps;

  /// Adds a recipe and returns its id.
  Future<String> create(RecipeDraft draft) => _db.transaction(() async {
    final (name, v, plan) = await _checked(draft);
    final now = _now().toUtc();
    final id = newId();
    await _db
        .into(_db.recipes)
        .insert(
          RecipesCompanion.insert(
            id: id,
            methodId: draft.methodId,
            name: name,
            doseGrams: v.doseGrams!,
            waterGrams: Value(v.waterGrams),
            beverageGrams: Value(v.beverageGrams),
            waterTempC: Value(v.waterTempC),
            grinderId: Value(v.grinderId),
            grindSetting: Value(v.grindSetting),
            grindClicks: Value(v.grindClicks),
            grindRpm: Value(v.grindRpm),
            notes: Value(blankToNull(draft.notes)),
            steps: Value(_steps(plan)),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  });

  /// Replaces every value of recipe [id].
  Future<void> update(String id, RecipeDraft draft) =>
      _db.transaction(() async {
        final (name, v, plan) = await _checked(draft);
        await (_db.update(_db.recipes)..where((t) => t.id.equals(id))).write(
          RecipesCompanion(
            methodId: Value(draft.methodId),
            name: Value(name),
            doseGrams: Value(v.doseGrams!),
            waterGrams: Value(v.waterGrams),
            beverageGrams: Value(v.beverageGrams),
            waterTempC: Value(v.waterTempC),
            grinderId: Value(v.grinderId),
            grindSetting: Value(v.grindSetting),
            grindClicks: Value(v.grindClicks),
            grindRpm: Value(v.grindRpm),
            notes: Value(blankToNull(draft.notes)),
            steps: Value(_steps(plan)),
            updatedAt: Value(_now().toUtc()),
          ),
        );
      });

  /// Deletes a recipe; the brews that followed it are unlinked and their
  /// `updatedAt` is bumped, so a merge sees the change (ADR-0010).
  Future<void> delete(String id) => _db.transaction(() async {
    await (_db.update(_db.brews)..where((t) => t.recipeId.equals(id))).write(
      BrewsCompanion(
        recipeId: const Value(null),
        updatedAt: Value(_now().toUtc()),
      ),
    );
    await (_db.delete(_db.recipes)..where((t) => t.id.equals(id))).go();
  });
}
