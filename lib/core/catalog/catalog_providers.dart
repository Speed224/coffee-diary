import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import 'catalog_kind.dart';
import 'catalog_repository.dart';

/// The catalog repository on the app database.
final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref.watch(appDatabaseProvider)),
);

/// Live values of one catalog kind (unsorted; sort with `sortCatalog`).
final catalogItemsProvider =
    StreamProvider.family<List<CatalogItem>, CatalogKind>(
      (ref, kind) => ref.watch(catalogRepositoryProvider).watch(kind),
    );

/// Coffees per custom/built-in value id of one kind.
final catalogUsageProvider =
    StreamProvider.family<Map<String, int>, CatalogKind>(
      (ref, kind) => ref.watch(catalogRepositoryProvider).watchUsage(kind),
    );
