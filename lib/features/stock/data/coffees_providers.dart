import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database_provider.dart';
import '../../../core/photos/photo_providers.dart';
import 'coffees_repository.dart';

/// The coffees repository on the app database.
final coffeesRepositoryProvider = Provider<CoffeesRepository>(
  (ref) => CoffeesRepository(
    ref.watch(appDatabaseProvider),
    photos: ref.watch(photoJanitorProvider),
  ),
);

/// Every coffee with its catalog values.
final coffeeViewsProvider = StreamProvider<List<CoffeeView>>(
  (ref) => ref.watch(coffeesRepositoryProvider).watchAll(),
);

/// One coffee by id; `null` data once it is deleted.
///
/// Read from [coffeeViewsProvider], which the Stock list keeps loaded, so a
/// detail opened from the list has its data in the first frame instead of
/// waiting for a query of its own.
final coffeeViewProvider = Provider.family<AsyncValue<CoffeeView?>, String>(
  (ref, id) => ref
      .watch(coffeeViewsProvider)
      .whenData((all) => all.where((v) => v.coffee.id == id).firstOrNull),
);
