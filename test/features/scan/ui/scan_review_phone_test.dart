import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/scan_kit.dart';
import '../../../helpers/scan_ui.dart';

/// Phone-size (360x640) review screen: every state, EN and IT, light and dark.

const _screen = Size(360, 640);

const _en = (
  fill: 'Fill the form',
  cont: 'Continue',
  failed: 'Can’t read this photo',
  nothing: 'No label text found',
  addSide: 'Add another side',
  allText: 'All text read',
);
const _it = (
  fill: 'Compila il modulo',
  cont: 'Continua',
  failed: 'Non riesco a leggere questa foto',
  nothing: 'Nessun testo trovato',
  addSide: 'Aggiungi un altro lato',
  allText: 'Tutto il testo letto',
);

const _manyFlavors =
    'Tasting notes: chocolate, jasmine, cherry, plum, caramel, honey, orange, '
    'lemon, almond, hazelnut, vanilla, blueberry';

void _expectOnScreen(WidgetTester tester, Finder f) {
  expect(f, findsOneWidget);
  final r = tester.getRect(f);
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(_screen.width));
  expect(r.bottom, lessThanOrEqualTo(_screen.height));
  expect(f.hitTestable(), findsOneWidget);
}

void main() {
  for (final (name, locale, words) in [
    ('EN', const Locale('en'), _en),
    ('IT', const Locale('it'), _it),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final settings = AppSettings(locale: locale, themeMode: mode);
      final tag = '$name ${mode.name}';

      testWidgets('$tag: list with all fields and 12 flavors', (tester) async {
        final rig = ReviewRig(tester);
        final sides = rig.sides('en_specialty')
          ..add(rig.image(pageOf([_manyFlavors])));
        await rig.open(sides, settings: settings, phone: true);
        await rig.untilRead();

        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(FilledButton, words.fill));
        expect(find.text(words.addSide), findsNothing); // three sides
        // The list scrolls to its last row, nothing overflows on the way.
        await tester.dragUntilVisible(
          find.text(words.allText),
          find.byType(Scrollable).first,
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(FilledButton, words.fill));
      });

      testWidgets('$tag: reading', (tester) async {
        final rig = ReviewRig(tester, ocr: GatedRecognizer());
        await rig.open(
          [
            rig.image(pageOf(['x'])),
          ],
          settings: settings,
          phone: true,
        );
        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(FilledButton, words.cont));
      });

      testWidgets('$tag: failed', (tester) async {
        final rig = ReviewRig(tester)..ocr.error = const OcrException('x');
        await rig.open(
          [
            rig.image(pageOf(['x'])),
          ],
          settings: settings,
          phone: true,
        );
        await rig.untilRead();
        expect(find.text(words.failed), findsOneWidget);
        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(FilledButton, words.cont));
        _expectOnScreen(tester, find.text(words.addSide));
      });

      testWidgets('$tag: nothing found', (tester) async {
        final rig = ReviewRig(tester);
        await rig.open(
          [
            rig.image(pageOf(['250 g'])),
          ],
          settings: settings,
          phone: true,
        );
        await rig.untilRead();
        expect(find.text(words.nothing), findsOneWidget);
        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(FilledButton, words.cont));
      });
    }
  }
}
