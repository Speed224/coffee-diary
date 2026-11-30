import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import 'photo_janitor.dart';
import 'photo_store.dart';

/// The photo files; `main` overrides it with the documents directory, tests
/// with a throw-away one.
final photoStoreProvider = Provider<PhotoStore>(
  (ref) => throw UnimplementedError('override photoStoreProvider'),
);

/// Folder of raw camera captures (`<temp>/captures`); overridden in `main`
/// and in tests.
final capturesDirProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('override capturesDirProvider'),
);

/// Deletes photo files nothing references.
final photoJanitorProvider = Provider<PhotoJanitor>(
  (ref) => PhotoJanitor(
    ref.watch(appDatabaseProvider),
    ref.watch(photoStoreProvider),
    captures: ref.watch(capturesDirProvider),
  ),
);
