import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:drift/drift.dart';

/// Bytes that start like a JPEG; [seed] makes files differ.
List<int> jpegBytes([int seed = 0]) => [
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  for (var i = 0; i < 64; i++) (i * 7 + seed) & 0xFF,
];

/// Bytes that start like a PNG.
List<int> pngBytes([int seed = 0]) => [
  0x89,
  0x50,
  0x4E,
  0x47,
  for (var i = 0; i < 64; i++) (i * 5 + seed) & 0xFF,
];

/// Writes a photo file at [path] (`photos/x.jpg`) in [store].
File writePhoto(PhotoStore store, String path, [List<int>? bytes]) {
  store.dir.createSync(recursive: true);
  return store.fileOf(path)..writeAsBytesSync(bytes ?? jpegBytes());
}

/// Inserts a coffee row, optionally with a photo path and `updatedAt`.
Future<void> insertCoffee(
  AppDatabase db,
  String id, {
  String? photoPath,
  DateTime? updatedAt,
}) {
  final t = updatedAt ?? DateTime.utc(2026, 3, 1, 12);
  return db
      .into(db.coffees)
      .insert(
        CoffeesCompanion.insert(
          id: id,
          name: 'Coffee $id',
          createdAt: t,
          updatedAt: t,
          photoPath: Value(photoPath),
        ),
      );
}

/// The photo files of [store] by file name.
Set<String> photoFileNames(PhotoStore store) => store.dir.existsSync()
    ? {
        for (final e in store.dir.listSync())
          if (e is File) e.uri.pathSegments.last,
      }
    : {};

/// A valid 1x1 PNG (decodable by the Flutter image codec).
List<int> tinyPng() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);
