import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalog/catalog_kind.dart';
import '../catalog/catalog_labels.dart';
import '../db/app_database.dart';
import '../db/database_provider.dart';
import '../l10n/l10n.dart';
import 'https_fetcher.dart';
import 'sync_engine.dart';
import 'sync_ids.dart';
import 'sync_repository.dart';
import 'sync_targets.dart';

/// The sync sources repository.
final syncRepositoryProvider = Provider<SyncRepository>(
  (ref) => SyncRepository(ref.watch(appDatabaseProvider)),
);

/// Every source, the default first.
final syncSourcesProvider = StreamProvider<List<SyncSource>>(
  (ref) => ref.watch(syncRepositoryProvider).watchSources(),
);

/// One source, or null.
final syncSourceProvider = StreamProvider.family<SyncSource?, String>(
  (ref, id) => ref.watch(syncRepositoryProvider).watchSource(id),
);

/// Per source id, how many records are still linked.
final syncLinkedCountsProvider = StreamProvider<Map<String, int>>(
  (ref) => ref.watch(syncRepositoryProvider).watchLinkedCounts(),
);

/// The source tags of a target's rows, by row id (ADR-0043).
final sourceTagsProvider =
    StreamProvider.family<Map<String, SourceTag>, String>(
      (ref, target) => ref.watch(syncRepositoryProvider).watchTags(target),
    );

/// Makes the fetcher of one run; tests override it with a fake.
final httpsFetcherFactoryProvider = Provider<HttpsFetcher Function()>(
  (ref) => IoHttpsFetcher.new,
);

/// The name keys of the built-in catalog values in every app locale, per
/// `catalog.<kind>` target: a synced value with such a label is skipped.
final syncBuiltInLabelsProvider = Provider<Map<String, Set<String>>>((ref) {
  final l10ns = [
    for (final locale in AppLocalizations.supportedLocales)
      lookupAppLocalizations(locale),
  ];
  return {
    for (final kind in CatalogKind.values)
      catalogTargetKey(kind): {
        for (final l10n in l10ns)
          for (final key in kind.builtInKeys)
            syncNameKey(catalogBuiltInLabel(l10n, kind, key)),
      },
  };
});

/// Runs sync, one run at a time; the state is "running" (every Sync button
/// is disabled meanwhile).
class SyncController extends Notifier<bool> {
  SyncEngine? _engine;

  @override
  bool build() => false;

  /// Syncs [targets] from every enabled source with a fresh fetcher; null
  /// when a run is already going.
  Future<SyncReport?> run(
    Set<String> targets, {
    void Function(SyncProgress)? onProgress,
  }) async {
    if (state) return null;
    state = true;
    final fetcher = ref.read(httpsFetcherFactoryProvider)();
    final engine = _engine = SyncEngine(
      ref.read(appDatabaseProvider),
      fetcher,
      builtInLabels: ref.read(syncBuiltInLabelsProvider),
    );
    try {
      return await engine.run(targets, onProgress: onProgress);
    } finally {
      fetcher.close();
      _engine = null;
      state = false;
    }
  }

  /// Stops the running download; nothing is written.
  void cancel() => _engine?.cancel();
}

/// The sync controller.
final syncControllerProvider = NotifierProvider<SyncController, bool>(
  SyncController.new,
);

/// Whether at least one source is on.
final anySourceEnabledProvider = Provider<bool?>(
  (ref) => ref
      .watch(syncSourcesProvider)
      .whenData((list) => list.any((s) => s.enabled))
      .value,
);
