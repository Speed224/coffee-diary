import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import 'ratings_repository.dart';

/// The ratings repository on the app database.
final ratingsRepositoryProvider = Provider<RatingsRepository>(
  (ref) => RatingsRepository(ref.watch(appDatabaseProvider)),
);

/// The rating of one brew with its tags; null when not rated.
final ratingEntryProvider = StreamProvider.family<RatingEntry?, String>(
  (ref, brewId) => ref.watch(ratingsRepositoryProvider).watch(brewId),
);
