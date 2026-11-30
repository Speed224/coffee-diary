import 'package:coffee_diary/core/ui/photo_field.dart';
import 'package:coffee_diary/core/ui/photo_thumb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/data_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/scan_kit.dart';

final _label = pageOf([
  'Hazel & Pine Roasters',
  'GATOMBA HILL',
  'Origin: Kenya',
  'Process: Washed',
  'Variety: SL28, SL34',
]);

/// Opens the edit form of coffee [id] from the Stock list.
Future<void> _edit(WidgetTester tester, String name) async {
  await tapText(tester, name);
  await appBarAction(tester, 'Edit');
}

/// Waits for the photo to be stored (progress dialog) after a pick.
Future<void> _pick(WidgetTester tester, String source) async {
  await tester.tap(find.text(source));
  await tester.pump();
  await untilIdle(tester);
}

void main() {
  group('saved coffee', () {
    testWidgets('Read the label: filled fields are kept, others added, '
        'nothing saved until Save', (tester) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open(phone: false);
      final id = await rig.seed(
        'Old name',
        photo: true,
        roaster: 'Old Roasters',
      );
      final before = await rig.coffee(id);
      rig.ocr.pages[rig.store.fileOf(before.photoPath!).path] = _label;
      await _edit(tester, 'Old name');

      await tester.tap(find.byType(PhotoField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read the label'));
      await tester.pump();
      await untilReviewRead(tester);
      expect(find.text('Check the label'), findsOneWidget);
      // Roaster and name are filled in the form: both say a pick replaces them.
      expect(
        find.text('Already filled: a selected value replaces it'),
        findsNWidgets(2),
      );
      await tapText(tester, 'Fill the form');

      // Filled text fields keep their value; empty catalog fields are filled.
      expect(
        find.widgetWithText(TextFormField, 'Old Roasters'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextFormField, 'Old name'), findsOneWidget);
      expect(find.text('Kenya'), findsOneWidget);
      expect(find.text('SL28, SL34'), findsOneWidget);
      // Nothing is saved until the form's Save.
      final unsaved = await rig.coffee(id);
      expect(unsaved.updatedAt, before.updatedAt);
      expect(unsaved.photoPath, before.photoPath);

      await tapSave(tester);
      await untilIdle(tester);
      expect(
        find.textContaining('Kenya', findRichText: true),
        findsWidgets, // the detail shows the origin
      );
      expect((await rig.coffee(id)).name, 'Old name');
    });

    testWidgets('Remove photo then Save deletes the file', (tester) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open();
      final id = await rig.seed('Snap', photo: true);
      await _edit(tester, 'Snap');
      await tester.tap(find.byType(PhotoField));
      await tester.pumpAndSettle();
      await tapText(tester, 'Remove photo');
      expect(find.text('Add a photo'), findsOneWidget);
      expect(rig.files(), hasLength(1)); // still there until Save

      await tapSave(tester);
      await untilIdle(tester);
      expect((await rig.coffee(id)).photoPath, isNull);
      await untilTrue(tester, () => rig.files().isEmpty);
    });

    testWidgets('Remove photo then discard keeps the file', (tester) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open();
      final id = await rig.seed('Snap', photo: true);
      await _edit(tester, 'Snap');
      await tester.tap(find.byType(PhotoField));
      await tester.pumpAndSettle();
      await tapText(tester, 'Remove photo');
      await goBack(tester);
      await tapText(tester, 'Discard');
      expect((await rig.coffee(id)).photoPath, isNotNull);
      expect(rig.files(), hasLength(1));
    });

    testWidgets('a photo taken then discarded leaves only the saved one', (
      tester,
    ) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open();
      await rig.seed('Snap', photo: true);
      rig.capture.script.add(rig.shot(null));
      await _edit(tester, 'Snap');
      await tester.tap(find.byType(PhotoField));
      await tester.pumpAndSettle();
      await _pick(tester, 'Choose from gallery');
      expect(rig.files(), hasLength(2));

      await goBack(tester);
      await tapText(tester, 'Discard');
      await untilIdle(tester);
      await untilTrue(tester, () => rig.files().length == 1);
    });
  });

  group('Stock and detail', () {
    testWidgets('card thumbnail, detail photo and viewer', (tester) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open();
      await rig.seed('Snap', photo: true);
      await rig.seed('Plain');
      expect(find.byType(PhotoThumb), findsOneWidget); // only the photo one

      await tapText(tester, 'Snap');
      expect(find.byType(PhotoField), findsOneWidget);
      await tester.tap(find.byType(PhotoField));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoField), findsOneWidget);

      await goBack(tester);
      await tapText(tester, 'Plain');
      expect(find.byType(PhotoField), findsNothing);
    });
  });
}
