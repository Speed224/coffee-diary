import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/data_ui.dart';
import '../../../helpers/fake_photo_capture.dart';
import '../../../helpers/fake_text_recognizer.dart';
import '../../../helpers/photo_files.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/scan_kit.dart';
import '../../../helpers/temp_dir.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

PhotoStore _storeOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(photoStoreProvider);

/// Scans a label of an existing coffee (no photo) up to the match card;
/// returns the database and the coffee id.
Future<(AppDatabase, String)> _scanKnownCoffee(WidgetTester tester) async {
  final capture = FakePhotoCapture();
  final ocr = FakeTextRecognizer();
  final shot = File('${createTestDir().path}/shot.jpg')
    ..writeAsBytesSync(jpegBytes());
  ocr.pages[shot.path] = pageOf([
    'HAZEL ROASTERS',
    'Gatomba Hill',
    'Origin: Kenya',
    'Roasted on 23/02/2026',
    'Net weight 250 g',
  ]);
  capture.script.add(shot);
  usePhoneView(tester);
  final db = await pumpCoffeeDiary(
    tester,
    overrides: [
      photoCaptureProvider.overrideWithValue(capture),
      textRecognizerProvider.overrideWithValue(ocr),
    ],
  );
  final coffeeId = await tester.runAsync(
    () => CoffeesRepository(db).create(
      const CoffeeDraft(name: 'Gatomba Hill', roaster: 'Hazel Roasters'),
    ),
  );
  await tapNavDestination(tester, 'Stock');

  await _tap(tester, find.byTooltip('Add coffee from photo'));
  await tester.tap(find.text('Choose from gallery'));
  await tester.pump();
  await untilIdle(tester);
  return (db, coffeeId!);
}

/// Adds a bag from the match card, with or without the scanned photo.
Future<void> _addBag(WidgetTester tester, {required bool usePhoto}) async {
  if (usePhoto) await _tap(tester, find.text('Use this photo for this coffee'));
  await _tap(tester, find.widgetWithText(FilledButton, 'Add bag'));
  expect(find.text('New bag'), findsOneWidget);
}

void main() {
  testWidgets('a known coffee: Add bag opens its prefilled bag form', (
    tester,
  ) async {
    final (db, coffeeId) = await _scanKnownCoffee(tester);
    expect(
      find.text(
        'You already have “Gatomba Hill” by Hazel Roasters. Add a bag?',
      ),
      findsOneWidget,
    );
    await _addBag(tester, usePhoto: true);

    expect(find.widgetWithText(TextFormField, '250'), findsOneWidget);
    expect(find.text('Feb 23, 2026'), findsOneWidget);
    // Nothing is saved before Save.
    expect(await tester.runAsync(() => db.select(db.lots).get()), isEmpty);

    await _tap(tester, find.text('Save'));
    await untilIdle(tester);
    final lot = (await tester.runAsync(() => db.select(db.lots).getSingle()))!;
    expect(lot.coffeeId, coffeeId);
    expect(lot.weightGrams, 250);
    expect(lot.roastDate, DateTime.utc(2026, 2, 23));
    final coffee = (await tester.runAsync(
      () => db.select(db.coffees).getSingle(),
    ))!;
    expect(coffee.photoPath, isNotNull);
    final store = _storeOf(tester);
    expect(await tester.runAsync(() => store.exists(coffee.photoPath)), isTrue);
    expect(find.text('Gatomba Hill'), findsWidgets); // the coffee detail
  });

  testWidgets('Back on the prefilled bag form asks; Discard drops it all', (
    tester,
  ) async {
    final (db, _) = await _scanKnownCoffee(tester);
    await _addBag(tester, usePhoto: true);
    final store = _storeOf(tester);
    expect(photoFileNames(store), hasLength(1));

    await _tap(tester, find.byType(BackButton));
    expect(find.text('Discard changes?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    await untilIdle(tester);

    expect(find.text('New bag'), findsNothing);
    expect(photoFileNames(store), isEmpty);
    expect(await tester.runAsync(() => db.select(db.lots).get()), isEmpty);
  });

  testWidgets('"Use photo" off: the bag is saved and the photo deleted', (
    tester,
  ) async {
    final (db, _) = await _scanKnownCoffee(tester);
    await _addBag(tester, usePhoto: false);
    final store = _storeOf(tester);
    await untilIdle(tester);
    expect(photoFileNames(store), isEmpty);

    await _tap(tester, find.text('Save'));
    await untilIdle(tester);
    expect(await tester.runAsync(() => db.select(db.lots).get()), hasLength(1));
    final coffee = (await tester.runAsync(
      () => db.select(db.coffees).getSingle(),
    ))!;
    expect(coffee.photoPath, isNull);
    expect(photoFileNames(store), isEmpty);
  });

  testWidgets('the coffee got a photo meanwhile: the scan photo is released', (
    tester,
  ) async {
    final (db, coffeeId) = await _scanKnownCoffee(tester);
    await _addBag(tester, usePhoto: true);
    final store = _storeOf(tester);
    final scanned = photoFileNames(store).single;
    const own = 'photos/0123456789abcdef0123456789abcdef.jpg';
    await tester.runAsync(() async {
      writePhoto(store, own);
      await (db.update(db.coffees)..where((t) => t.id.equals(coffeeId))).write(
        const CoffeesCompanion(photoPath: Value(own)),
      );
    });

    await _tap(tester, find.text('Save'));
    await untilIdle(tester);
    expect(await tester.runAsync(() => db.select(db.lots).get()), hasLength(1));
    final coffee = (await tester.runAsync(
      () => db.select(db.coffees).getSingle(),
    ))!;
    expect(coffee.photoPath, own);
    expect(photoFileNames(store), isNot(contains(scanned)));
    expect(photoFileNames(store), hasLength(1));
  });
}
