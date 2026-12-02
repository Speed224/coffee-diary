import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import 'grinders_repository.dart';
import 'methods_repository.dart';
import 'recipes_repository.dart';
import 'waters_repository.dart';

/// The methods repository on the app database.
final methodsRepositoryProvider = Provider<MethodsRepository>(
  (ref) => MethodsRepository(ref.watch(appDatabaseProvider)),
);

/// The grinders repository on the app database.
final grindersRepositoryProvider = Provider<GrindersRepository>(
  (ref) => GrindersRepository(ref.watch(appDatabaseProvider)),
);

/// The recipes repository on the app database.
final recipesRepositoryProvider = Provider<RecipesRepository>(
  (ref) => RecipesRepository(ref.watch(appDatabaseProvider)),
);

/// Every method, hidden included (unsorted; sort with `sortMethods`).
final brewMethodsProvider = StreamProvider<List<BrewMethod>>(
  (ref) => ref.watch(methodsRepositoryProvider).watchAll(),
);

/// Every grinder, archived included (unsorted).
final grindersProvider = StreamProvider<List<Grinder>>(
  (ref) => ref.watch(grindersRepositoryProvider).watchAll(),
);

/// Every recipe (unsorted).
final recipesProvider = StreamProvider<List<Recipe>>(
  (ref) => ref.watch(recipesRepositoryProvider).watchAll(),
);

/// One method by id; null when missing.
final brewMethodProvider = StreamProvider.family<BrewMethod?, String>(
  (ref, id) => ref.watch(methodsRepositoryProvider).watch(id),
);

/// One grinder by id; null when missing.
final grinderProvider = StreamProvider.family<Grinder?, String>(
  (ref, id) => ref.watch(grindersRepositoryProvider).watch(id),
);

/// One recipe by id; null when missing.
final recipeProvider = StreamProvider.family<Recipe?, String>(
  (ref, id) => ref.watch(recipesRepositoryProvider).watch(id),
);

/// The waters repository on the app database.
final watersRepositoryProvider = Provider<WatersRepository>(
  (ref) => WatersRepository(ref.watch(appDatabaseProvider)),
);

/// Every water, archived included (unsorted; sort with `sortByUserOrder`).
final watersProvider = StreamProvider<List<Water>>(
  (ref) => ref.watch(watersRepositoryProvider).watchAll(),
);

/// Whether at least one brew has a water (the stats water filter shows
/// then; the presets alone do not make it useful).
final anyBrewWaterProvider = StreamProvider<bool>(
  (ref) => ref.watch(watersRepositoryProvider).watchAnyBrewed(),
);

/// One water by id; null when missing.
final waterProvider = StreamProvider.family<Water?, String>(
  (ref, id) => ref.watch(watersRepositoryProvider).watch(id),
);
