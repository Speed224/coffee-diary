import 'dart:io';

import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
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

void main() {
  testWidgets('a known coffee: Add bag opens its prefilled bag form', (
    tester,
  ) async {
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

    expect(
      find.text(
        'You already have “Gatomba Hill” by Hazel Roasters. Add a bag?',
      ),
      findsOneWidget,
    );
    await _tap(tester, find.text('Use this photo for this coffee'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Add bag'));

    expect(find.text('New bag'), findsOneWidget);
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
    final store = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).read(photoStoreProvider);
    expect(await tester.runAsync(() => store.exists(coffee.photoPath)), isTrue);
    expect(find.text('Gatomba Hill'), findsWidgets); // the coffee detail
  });
}
