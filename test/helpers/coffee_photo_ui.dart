import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'data_ui.dart';
import 'fake_photo_capture.dart';
import 'fake_text_recognizer.dart';
import 'fixtures.dart';
import 'photo_files.dart';
import 'pump_app.dart';
import 'temp_dir.dart';

/// The real app with fake camera and recognizer, plus helpers to seed coffees
/// that already have a photo file.
class CoffeePhotoRig {
  /// Creates the rig; call [open] to pump the app.
  CoffeePhotoRig(this.tester);

  /// The test driver.
  final WidgetTester tester;

  /// Scripted camera/gallery.
  final FakePhotoCapture capture = FakePhotoCapture();

  /// Scripted recognizer.
  final FakeTextRecognizer ocr = FakeTextRecognizer();

  /// The in-memory database.
  late AppDatabase db;

  /// The app's photo store.
  late PhotoStore store;

  final Directory _dir = createTestDir();

  /// A capture file that reads as [page] (empty page when null).
  File shot(OcrPage? page, [String name = 'shot']) {
    final file = File('${_dir.path}/$name${ocr.pages.length}.jpg')
      ..writeAsBytesSync(jpegBytes(ocr.pages.length));
    if (page != null) ocr.pages[file.path] = page;
    return file;
  }

  /// Pumps the app on the Stock tab.
  Future<void> open({
    AppSettings settings = const AppSettings(),
    bool phone = true,
  }) async {
    if (phone) {
      usePhoneView(tester);
    } else {
      useTallView(tester);
    }
    db = await pumpCoffeeDiary(
      tester,
      settings: settings,
      overrides: [
        photoCaptureProvider.overrideWithValue(capture),
        textRecognizerProvider.overrideWithValue(ocr),
      ],
    );
    store = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).read(photoStoreProvider);
    await tapNavDestination(
      tester,
      settings.locale?.languageCode == 'it' ? 'Scorte' : 'Stock',
    );
  }

  /// Adds a coffee with a bag and, with [photo], a real photo file.
  /// Returns its id.
  Future<String> seed(
    String name, {
    bool photo = false,
    String? roaster,
  }) async {
    final id = await Fixtures(db).coffee(name: name, roaster: roaster);
    await Fixtures(db).lot(id);
    if (photo) {
      final path = store.newPath();
      writePhoto(store, path, tinyPng());
      await insertPhotoPath(db, id, path);
      store.unpin(path); // a saved coffee's photo is no longer pinned
    }
    await tester.pumpAndSettle();
    return id;
  }

  /// The coffee row [id].
  Future<Coffee> coffee(String id) =>
      (db.select(db.coffees)..where((t) => t.id.equals(id))).getSingle();

  /// The photo file names currently in the store.
  Set<String> files() => photoFileNames(store);
}

/// Sets `coffees.photoPath` of [id].
Future<void> insertPhotoPath(AppDatabase db, String id, String path) =>
    (db.update(db.coffees)..where((t) => t.id.equals(id))).write(
      CoffeesCompanion(photoPath: Value(path)),
    );

/// Waits until the review screen is open and has finished reading.
Future<void> untilReviewRead(WidgetTester tester) async {
  await untilTrue(
    tester,
    () => find.text('Check the label').evaluate().isNotEmpty,
  );
  await untilTrue(
    tester,
    () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
  );
  await tester.pumpAndSettle();
}
