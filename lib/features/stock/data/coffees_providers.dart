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
final coffeeViewProvider = StreamProvider.family<CoffeeView?, String>(
  (ref, id) => ref.watch(coffeesRepositoryProvider).watch(id),
);
