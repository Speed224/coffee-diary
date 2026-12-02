import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/equipment_ui.dart';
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
      expect(prefill.altitude, const Altitude(1800, 1800));
      expect(prefill.itemIds[CatalogKind.origin], hasLength(1));
      expect(prefill.itemIds[CatalogKind.variety], hasLength(2));
      expect(prefill.notes, isNull);
      expect(
        await tester.runAsync(() => rig.db.select(rig.db.coffees).get()),
        isEmpty,
      );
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
  });
}
