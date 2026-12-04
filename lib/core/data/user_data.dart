import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';

/// Whether the user has stored anything: a coffee, bag, brew, grinder, water
/// or recipe (built-in methods and catalog values are seeded, so they do not
/// count). Drives the empty Home's "Restore it" link (R16).
final hasUserDataProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db
      .customSelect(
        'SELECT EXISTS(SELECT 1 FROM coffees) '
        'OR EXISTS(SELECT 1 FROM lots) '
        'OR EXISTS(SELECT 1 FROM brews) '
        'OR EXISTS(SELECT 1 FROM grinders) '
        'OR EXISTS(SELECT 1 FROM waters) '
        'OR EXISTS(SELECT 1 FROM recipes) AS has',
        readsFrom: {
          db.coffees,
          db.lots,
          db.brews,
          db.grinders,
          db.waters,
          db.recipes,
        },
      )
      .watchSingle()
      .map((row) => row.read<bool>('has'));
});
