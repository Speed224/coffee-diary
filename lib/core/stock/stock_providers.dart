import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import '../settings/settings_providers.dart';
import 'depletion.dart';
import 'lots_repository.dart';
import 'stock_math.dart';

/// The lots repository on the app database.
final lotsRepositoryProvider = Provider<LotsRepository>(
  (ref) => LotsRepository(ref.watch(appDatabaseProvider)),
);

/// Every bag with its used grams.
final lotStocksProvider = StreamProvider<List<LotStock>>(
  (ref) => ref.watch(lotsRepositoryProvider).watchAll(),
);

/// Every bag with its coffee (unsorted; the bag picker orders them).
final lotChoicesProvider = StreamProvider<List<LotChoice>>(
  (ref) => ref.watch(lotsRepositoryProvider).watchChoices(),
);

/// The removals of one bag, newest first (ADR-0054).
final lotWithdrawalsProvider =
    StreamProvider.family<List<LotWithdrawal>, String>(
      (ref, lotId) => ref.watch(lotsRepositoryProvider).watchWithdrawals(lotId),
    );

/// The depletion check, reading the auto-archive setting when it runs.
final depletionServiceProvider = Provider<DepletionService>(
  (ref) => DepletionService(
    ref.watch(lotsRepositoryProvider),
    ref.watch(appDatabaseProvider),
    autoArchive: () => ref.read(settingsProvider).autoArchiveFinishedLots,
  ),
);
