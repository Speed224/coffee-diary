import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import '../stock/stock_providers.dart';
import 'brews_repository.dart';

/// The brews repository on the app database.
final brewsRepositoryProvider = Provider<BrewsRepository>(
  (ref) => BrewsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(depletionServiceProvider),
  ),
);

/// Every brew, newest first.
final diaryProvider = StreamProvider<List<BrewEntry>>(
  (ref) => ref.watch(brewsRepositoryProvider).watchDiary(),
);

/// One brew with its rows; null when missing.
final brewEntryProvider = StreamProvider.family<BrewEntry?, String>(
  (ref, id) => ref.watch(brewsRepositoryProvider).watch(id),
);

/// When each method was last used (method id to latest brew time).
final methodLastUsedProvider = StreamProvider<Map<String, DateTime>>(
  (ref) => ref.watch(brewsRepositoryProvider).watchMethodLastUsed(),
);
