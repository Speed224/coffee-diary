import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/equipment_ui.dart';
import '../../../helpers/scan_kit.dart';
import '../../../helpers/scan_ui.dart';

Finder get _fill => find.widgetWithText(FilledButton, 'Fill the form');

Future<ReviewRig> _open(
  WidgetTester tester,
  String fixture, {
  Set<ScanField> filled = const {},
}) async {
  final rig = ReviewRig(tester);
  await rig.open(rig.sides(fixture), filled: filled);
  await rig.untilRead();
  return rig;
}

Future<ReviewRig> _noText(WidgetTester tester) async {
  final rig = ReviewRig(tester);
  await rig.open([
    rig.image(pageOf(['250 g', 'Best before 12/2026'])),
  ]);
  await rig.untilRead();
  return rig;
}

/// Adds a side through the sheet and waits for the re-read.
Future<void> _addSide(WidgetTester tester, ReviewRig rig, String source) async {
  await tapText(tester, 'Add another side');
  await tester.tap(find.text(source));
  await tester.pump();
  await rig.untilRead();
}

void main() {
  group('states', () {
    testWidgets('reading: spinner and message, Fill disabled, then the list', (
      tester,
    ) async {
      final ocr = GatedRecognizer();
      final rig = ReviewRig(tester, ocr: ocr);
      await rig.open(rig.sides('en_specialty'));

      expect(find.text('Reading the label…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'))
            .onPressed,
        isNull,
      );
      expect(find.text('Add another side'), findsNothing);

      ocr.gate.complete();
      await rig.untilRead();
      expect(find.text('Reading the label…'), findsNothing);
      expect(find.text('Kenya'), findsOneWidget);
      expect(tester.widget<FilledButton>(_fill).onPressed, isNotNull);
    });

    testWidgets('failed: message, Continue closes with null, side kept', (
      tester,
    ) async {
      final rig = ReviewRig(tester)..ocr.error = const OcrException('x');
      await rig.open(rig.sides('en_specialty'));
      await rig.untilRead();

      expect(find.text('Can’t read this photo'), findsOneWidget);
      expect(find.text('You can fill the form by hand.'), findsOneWidget);
      expect(find.text('Fill the form'), findsNothing);
      expect(find.text('Add another side'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(rig.closed, isTrue);
      expect(rig.result, isNull);
    });

    testWidgets('nothing found: message, Continue closes with null', (
      tester,
    ) async {
      final rig = await _noText(tester);
      expect(find.text('No label text found'), findsOneWidget);
      expect(find.text('Fill the form'), findsNothing);
      await tapText(tester, 'Continue');
      expect(rig.closed, isTrue);
      expect(rig.result, isNull);
    });
  });

  group('preselection', () {
    testWidgets('confident values are on, others off', (tester) async {
      await _open(tester, 'en_specialty');
      for (final on in [
        'Kenya',
        'Washed',
        'Light',
        'SL28',
        'SL34',
        'Blackcurrant',
        'Nyeri',
        'Karindundu Estate',
      ]) {
        expect(chipOn(tester, on), isTrue, reason: on);
      }
      // Alternatives for the same single-value field start off.
      expect(chipOn(tester, 'Hazelandpine'), isFalse);
      expect(chipOn(tester, 'Hazel & Pine Coffee Roasters'), isTrue);
    });
  });

  group('result', () {
    testWidgets('Fill pops the selected values, nothing is saved', (
      tester,
    ) async {
      final rig = await _open(tester, 'en_specialty');
      await tapText(tester, 'Fill the form');

      expect(rig.closed, isTrue);
      final prefill = rig.result!;
      expect(prefill.texts[ScanField.roaster], 'Hazel & Pine Coffee Roasters');
      expect(prefill.texts[ScanField.name], 'Gatomba Hill');
      expect(prefill.texts[ScanField.region], 'Nyeri');
      expect(prefill.itemIds[CatalogKind.origin], hasLength(1));
      expect(prefill.itemIds[CatalogKind.variety], hasLength(2));
      expect(prefill.notes, isNull);
      expect(
        await tester.runAsync(() => rig.db.select(rig.db.coffees).get()),
        isEmpty,
      );
    });

    testWidgets('toggling off a chip removes it; clearing a single field too', (
      tester,
    ) async {
      final rig = await _open(tester, 'en_specialty');
      await tapChip(tester, 'SL34');
      await tapChip(tester, 'Kenya');
      expect(chipOn(tester, 'SL34'), isFalse);
      expect(chipOn(tester, 'Kenya'), isFalse);
      await tapText(tester, 'Fill the form');

      final prefill = rig.result!;
      expect(prefill.itemIds[CatalogKind.variety], hasLength(1));
      expect(prefill.itemIds.containsKey(CatalogKind.origin), isFalse);
    });

    testWidgets('"Add this text to the notes" hands back every line read', (
      tester,
    ) async {
      final rig = await _open(tester, 'en_specialty');
      await tapText(tester, 'All text read');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tapText(tester, 'Fill the form');
      expect(rig.result!.notes, contains('GATOMBA HILL'));
      expect(rig.result!.notes, contains('Whole Bean'));
    });

    testWidgets('a new value is created in the catalog only on Fill', (
      tester,
    ) async {
      final rig = ReviewRig(tester);
      await rig.open([
        rig.image(pageOf(['Origin: Kenya', 'Variety: Zorbix 7'])),
      ]);
      await rig.untilRead();
      Future<int> customVarieties() async => (await tester.runAsync(
        () => rig.db.select(rig.db.catalogItems).get(),
      ))!.where((i) => i.label == 'Zorbix 7').length;

      expect(chipOn(tester, 'Zorbix 7'), isFalse); // new values start off
      await tapChip(tester, 'Zorbix 7');
      expect(await customVarieties(), 0); // picking alone creates nothing
      await tapText(tester, 'Fill the form');
      expect(await customVarieties(), 1);
      expect(rig.result!.itemIds[CatalogKind.variety], hasLength(1));
    });
  });

  group('sides', () {
    testWidgets('add up to three sides; the toggles survive a re-read', (
      tester,
    ) async {
      final rig = ReviewRig(tester);
      final front = rig.image(
        pageOf(['Hazel Roasters', 'Origin: Kenya', 'Roast level: Light']),
      );
      final back = rig.image(
        pageOf(['Process: Washed', 'Tasting notes: Grapefruit, Plum']),
      );
      final third = rig.image(pageOf(['Variety: Bourbon']));
      rig.capture.script.addAll([back, third]);
      await rig.open([front]);
      await rig.untilRead();

      await tapChip(tester, 'Kenya'); // user turns an origin off
      await tapChip(tester, 'Light');
      expect(chipOn(tester, 'Kenya'), isFalse);

      await _addSide(tester, rig, 'Choose from gallery');
      expect(chipOn(tester, 'Kenya'), isFalse);
      expect(chipOn(tester, 'Light'), isFalse);
      expect(chipOn(tester, 'Washed'), isTrue);
      expect(rig.ocr.recognized, [front.path, back.path]); // front cached

      await _addSide(tester, rig, 'Take a photo');
      expect(chipOn(tester, 'Kenya'), isFalse);
      expect(find.text('Add another side'), findsNothing); // 3 sides
      expect(rig.ocr.recognized, [front.path, back.path, third.path]);
    });
  });
}
