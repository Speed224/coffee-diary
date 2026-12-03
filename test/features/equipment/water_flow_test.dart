import 'dart:io';

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/equipment/water_values.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/icon_action_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/data_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fake_https_fetcher.dart';
import '../../helpers/fake_photo_capture.dart';
import '../../helpers/fake_text_recognizer.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/scan_kit.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

// Water list, form and label reading at phone size (spec r4-waters §7).

const _labelA = [
  'ACQUA MINERALE NATURALE',
  'pH alla sorgente 7,62',
  'Conducibilità elettrica specifica a 20°C 231 µS/cm',
  'Residuo fisso a 180°C 158 mg/l',
  'Durezza 11,8 °f',
  'Calcio Ca++ 39,8',
  'Magnesio Mg++ 4,6',
  'Sodio Na+ 3,2',
  'Potassio K+ 0,8',
  'Bicarbonato HCO3- 128',
  'Solfati SO4-- 18,5',
  'Cloruri Cl- 4,1',
  'Nitrati NO3- 5,6',
];

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // A focused field scrolls itself back into view: close the keyboard first.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The app at 360x640 on the new-water form.
Future<(AppDatabase, FakePhotoCapture, FakeTextRecognizer)> _openNewWater(
  WidgetTester tester,
) async {
  usePhoneView(tester);
  final capture = FakePhotoCapture();
  final ocr = FakeTextRecognizer();
  final db = await pumpCoffeeDiary(
    tester,
    overrides: [
      photoCaptureProvider.overrideWithValue(capture),
      textRecognizerProvider.overrideWithValue(ocr),
    ],
  );
  await goTo(tester, AppRoutes.waters);
  expect(find.text('No waters yet'), findsOneWidget);
  await _tap(tester, find.byType(FloatingActionButton));
  expect(find.text('New water'), findsOneWidget);
  return (db, capture, ocr);
}

bool _visible(String label) => find
    .widgetWithText(TextFormField, label)
    .hitTestable()
    .evaluate()
    .isNotEmpty;

void main() {
  testWidgets('read the label: eleven chips, fill, readout, save, list row', (
    tester,
  ) async {
    final (db, capture, ocr) = await _openNewWater(tester);
    final shot = File('${createTestDir().path}/label.jpg')
      ..writeAsBytesSync(jpegBytes());
    ocr.pages[shot.path] = pageOf(_labelA);
    capture.script.add(shot);
    await tester.enterText(fieldOf('Name'), 'Aurora');
    await endEditing(tester);
    await tester.pump();

    await _tap(tester, find.text('Read the label'));
    await _tap(tester, find.text('Choose from gallery'));
    await untilReviewRead(tester);
    expect(find.text('Values read'), findsOneWidget);
    final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
    expect(chips, hasLength(11));
    expect(chips.every((c) => c.selected), isTrue);
    expect(find.text('Calcium 39.8 mg/L'), findsOneWidget);
    expect(find.text('pH 7.62'), findsOneWidget);
    // Fill floats with its label; no bar.
    expect(find.widgetWithText(LabelFab, 'Fill the form'), findsOneWidget);
    expect(find.byType(ActionBarFrame), findsNothing);
    await _tap(tester, find.text('Fill the form'));

    expect(find.text('New water'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '158'), findsOneWidget);
    // An advanced value came: "Other minerals" is open.
    await tester.ensureVisible(fieldOf('Sodium'));
    await tester.pumpAndSettle();
    expect(_visible('Sodium'), isTrue);
    expect(find.textContaining('(11.8 °f)'), findsOneWidget);
    // The capture is never kept.
    await untilTrue(tester, () => !shot.existsSync());

    await tapSave(tester);
    await untilIdle(tester);
    expect(find.text('Waters'), findsOneWidget);
    expect(find.text('Aurora'), findsOneWidget);
    expect(
      find.text('Bottled · TDS 158 mg/L · Hardness 11.8 °f'),
      findsOneWidget,
    );
    expect(find.text('Good'), findsOneWidget);
    final water = await tester.runAsync(() => db.select(db.waters).getSingle());
    expect(water!.values, hasLength(11));
    expect(water.values[WaterParam.conductivity], 231);
    expect(water.values[WaterParam.ph], 7.62);
  });

  testWidgets('an invalid value in a closed "Other minerals" reopens it', (
    tester,
  ) async {
    final (db, _, _) = await _openNewWater(tester);
    await tester.enterText(fieldOf('Name'), 'Tap');
    await endEditing(tester);
    await _tap(tester, find.text('Other minerals'));
    await tester.enterText(fieldOf('Sodium'), '30000');
    await endEditing(tester);
    await tester.pump();
    await _tap(tester, find.text('Other minerals'));
    expect(_visible('Sodium'), isFalse);

    await tapSave(tester);
    await tester.pumpAndSettle();
    expect(find.text('New water'), findsOneWidget);
    await tester.ensureVisible(fieldOf('Sodium'));
    await tester.pumpAndSettle();
    expect(_visible('Sodium'), isTrue);
    expect(find.text('Enter a value from 0 to 20,000'), findsOneWidget);
    expect(await tester.runAsync(() => db.select(db.waters).get()), isEmpty);
  });

  testWidgets('a synced water: hint, meter, verdict and the "?" sheet', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    await syncInto(db);
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.waters);
    expect(find.text('Excellent'), findsOneWidget);
    await _tap(tester, find.text('Levissima'));
    expect(find.text('Edit water'), findsOneWidget);
    // The short line stays; the rest is behind "?".
    expect(find.text('Values from the bottle label.'), findsOneWidget);
    await _tap(tester, find.byTooltip('More info'));
    expect(find.textContaining('check your bottle'), findsOneWidget);
    await tester.tapAt(const Offset(180, 40)); // outside the sheet
    await tester.pumpAndSettle();
    expect(find.textContaining('check your bottle'), findsNothing);
    await tester.ensureVisible(find.text('For coffee'));
    await tester.pumpAndSettle();
    expect(find.textContaining('TDS meter ≈ 68 ppm'), findsOneWidget);
    expect(find.text('Excellent'), findsOneWidget);

    await _tap(tester, find.byTooltip('How is this judged?'));
    expect(find.text('How the water is judged'), findsOneWidget);
    expect(find.text('Hardness 65 mg/L CaCO₃ · Excellent'), findsOneWidget);
    final sheet = find.byType(SingleChildScrollView).last;
    await tester.scrollUntilVisible(
      find.text('151 or more'),
      200,
      scrollable: find
          .descendant(of: sheet, matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('151 or more'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Sources'),
      300,
      scrollable: find
          .descendant(of: sheet, matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Sources'), findsOneWidget);
  });

  testWidgets('the Waters app bar "?" next to Sync opens how waters are '
      'judged, with no water of its own (R9)', (tester) async {
    usePhoneView(tester);
    await pumpCoffeeDiary(tester);
    await goTo(tester, AppRoutes.waters);
    final help = find.byTooltip('How are waters judged?');
    final sync = find.byTooltip('Sync online');
    expect(help, findsOneWidget);
    // Right after Sync, in the app bar.
    expect(find.ancestor(of: help, matching: find.byType(AppBar)), findsOne);
    expect(tester.getCenter(help).dx, greaterThan(tester.getCenter(sync).dx));
    await _tap(tester, help);
    expect(find.text('How the water is judged'), findsOneWidget);
    expect(find.textContaining('CaCO₃ ·'), findsNothing); // no "this water"
    final sheet = find.byType(SingleChildScrollView).last;
    await tester.scrollUntilVisible(
      find.text('Sources'),
      300,
      scrollable: find
          .descendant(of: sheet, matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Sources'), findsOneWidget);
  });
}
