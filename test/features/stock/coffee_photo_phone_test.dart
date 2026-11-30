import 'package:coffee_diary/app/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/equipment_ui.dart';

/// Phone-size (360x640) checks for the photo entry points of Stock and the
/// coffee form.

const _screen = Size(360, 640);

void main() {
  testWidgets('keyboard open: Save and the focused field stay visible', (
    tester,
  ) async {
    final rig = CoffeePhotoRig(tester);
    await rig.open();
    final id = await rig.seed('Snap', photo: true);
    await goTo(tester, AppRoutes.coffeeEdit(id));

    const keyboard = 300.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(fieldOf('Name'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(save.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(save).bottom,
      lessThanOrEqualTo(_screen.height - keyboard),
    );
    final name = tester.getRect(fieldOf('Name'));
    expect(name.bottom, lessThanOrEqualTo(_screen.height - keyboard));
    expect(name.top, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);
  });
}
