import 'dart:io';

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/equipment/water_values.dart';
import 'package:coffee_diary/core/equipment/waters_repository.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/coffee_photo_ui.dart';
import '../../../helpers/data_ui.dart';
import '../../../helpers/equipment_ui.dart';
import '../../../helpers/fake_photo_capture.dart';
import '../../../helpers/fake_text_recognizer.dart';
import '../../../helpers/photo_files.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/scan_kit.dart';
import '../../../helpers/temp_dir.dart';

// A water label of a water the user already has (ADR-0046).

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The app with the water "Levissima" ([brand], no values) and one label
/// photo of [lines] ready; returns the database and the water.
Future<(AppDatabase, Water)> _pumpWithLabel(
  WidgetTester tester,
  List<String> lines, {
  String? brand,
}) async {
  usePhoneView(tester);
  final capture = FakePhotoCapture();
  final ocr = FakeTextRecognizer();
  final shot = File('${createTestDir().path}/label.jpg')
    ..writeAsBytesSync(jpegBytes());
  ocr.pages[shot.path] = pageOf(lines);
  capture.script.add(shot);
  final db = await pumpCoffeeDiary(
    tester,
    overrides: [
      photoCaptureProvider.overrideWithValue(capture),
      textRecognizerProvider.overrideWithValue(ocr),
    ],
  );
  final known = await tester.runAsync(
    () => WatersRepository(db)
        .create(WaterDraft(name: 'Levissima', brand: brand, values: const {})),
  );
  return (db, known!);
}

/// Reads the label from the open water form.
Future<void> _readLabel(WidgetTester tester) async {
  await _tap(tester, find.text('Read the label'));
  await _tap(tester, find.text('Choose from gallery'));
  await untilReviewRead(tester);
}

const _label = [
  'LEVlSSIMA',
  'Residuo fisso a 180°C 80 mg/l',
  'Calcio Ca++ 19,2',
];

void main() {
  testWidgets(
    '"LEVlSSIMA": the known water is offered, Update fills its form',
    (tester) async {
      final (db, known) = await _pumpWithLabel(tester, _label);
      await goTo(tester, AppRoutes.waterNew);
      await _readLabel(tester);

      expect(
        find.text('You already have “Levissima”. Update it with these values?'),
        findsOneWidget,
      );
      // The known name is a normal chip, preselected (the form has none).
      final name = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Levissima'),
      );
      expect(name.selected, isTrue);

      // Only Add and Save are icon-only: Update keeps its text (R6).
      expect(
        find.widgetWithText(FilledButton, 'Update this water'),
        findsOneWidget,
      );
      expect(find.text('It’s a different water'), findsOneWidget);
      await _tap(tester, find.text('Update this water'));
      expect(find.text('Edit water'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '80'), findsOneWidget);
      await tapSave(tester);
      await untilIdle(tester);

      final rows = await tester.runAsync(() => db.select(db.waters).get());
      expect(rows, hasLength(1));
      expect(rows!.single.id, known.id);
      expect(rows.single.values, {
        WaterParam.tds: 80,
        WaterParam.calcium: 19.2,
      });
    },
  );

  testWidgets('Update keeps what was typed in the new-water form', (
    tester,
  ) async {
    final (db, _) = await _pumpWithLabel(tester, [
      'LEVlSSIMA',
      'Residuo fisso a 180°C 120 mg/l',
      'Calcio Ca++ 19,2',
    ]);
    await goTo(tester, AppRoutes.waterNew);
    await typeInto(tester, 'TDS at 180 °C', '80');
    await _readLabel(tester);
    await _tap(tester, find.text('Update this water'));

    expect(find.text('Edit water'), findsOneWidget);
    // Typed TDS wins (its chip started off); the label adds calcium.
    expect(find.widgetWithText(TextFormField, '80'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '120'), findsNothing);
    expect(find.widgetWithText(TextFormField, '19.2'), findsOneWidget);
    await tapSave(tester);
    await untilIdle(tester);

    final rows = await tester.runAsync(() => db.select(db.waters).get());
    expect(rows!.single.values, {WaterParam.tds: 80, WaterParam.calcium: 19.2});
  });

  testWidgets('Update, Back, Discard: the known water stays as it was', (
    tester,
  ) async {
    final (db, known) = await _pumpWithLabel(tester, _label);
    await goTo(tester, AppRoutes.waterNew);
    await _readLabel(tester);
    await _tap(tester, find.text('Update this water'));
    expect(find.text('Edit water'), findsOneWidget);

    await goBack(tester);
    await _tap(tester, find.text('Discard'));
    await untilIdle(tester);

    expect(find.text('Edit water'), findsNothing);
    expect(find.text('New water'), findsNothing);
    final rows = await tester.runAsync(() => db.select(db.waters).get());
    expect(rows, hasLength(1));
    expect(rows!.single.id, known.id);
    expect(rows.single.name, 'Levissima');
    expect(rows.single.values, isEmpty);
  });

  testWidgets('editing a water: no card, name and brand chips start off', (
    tester,
  ) async {
    final (_, known) = await _pumpWithLabel(tester, [
      'LEVlSSIMA',
      'SAN PELLEGRIN0',
      'Residuo fisso a 180°C 80 mg/l',
    ], brand: 'San Pellegrino');
    await goTo(tester, AppRoutes.waterEdit(known.id));
    await _readLabel(tester);

    expect(find.text('Update this water'), findsNothing);
    for (final text in ['Levissima', 'San Pellegrino']) {
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, text),
      );
      expect(chip.selected, isFalse, reason: text);
    }
    // The name and brand rows say a pick replaces the form's value (the
    // stored water has no TDS, so the values row does not).
    expect(
      find.text('Already filled: a selected value replaces it'),
      findsNWidgets(2),
    );
  });
}
