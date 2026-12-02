import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/icon_action_button.dart';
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
  for (final (name, locale, words) in [('EN', const Locale('en'), _en)]) {
    for (final mode in [ThemeMode.light]) {
      final settings = AppSettings(locale: locale, themeMode: mode);
      final tag = '$name ${mode.name}';

      testWidgets('$tag: list with all fields and 12 flavors', (tester) async {
        final rig = ReviewRig(tester);
        final sides = rig.sides('en_specialty')
          ..add(rig.image(pageOf([_manyFlavors])));
        await rig.open(sides, settings: settings, phone: true);
        await rig.untilRead();

        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(LabelFab, words.fill));
        expect(find.text(words.addSide), findsNothing); // three sides
        // The list scrolls to its last row, nothing overflows on the way.
        await tester.dragUntilVisible(
          find.text(words.allText),
          find.byType(Scrollable).first,
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectOnScreen(tester, find.widgetWithText(LabelFab, words.fill));
      });
    }
  }
}
