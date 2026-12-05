import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import 'maintenance_math.dart';
import 'maintenance_repository.dart';

/// The maintenance repository on the app database.
final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
  (ref) => MaintenanceRepository(ref.watch(appDatabaseProvider)),
);

/// Every maintenance item with its derived state, due ones first.
final maintenanceStatusesProvider = StreamProvider<List<MaintenanceStatus>>(
  (ref) => ref.watch(maintenanceRepositoryProvider).watchAll(DateTime.now),
);
