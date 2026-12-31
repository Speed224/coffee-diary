import 'package:coffee_diary/app/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/equipment_ui.dart';

/// Phone-size (360x640) checks for the photo entry points of Stock and the
/// coffee form.

void main() {
  testWidgets('keyboard open: Save above it, the focused field stays visible', (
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

    // Save rides on the keyboard, below the field (R25).
    final save = saveButton();
    expect(save.hitTestable(), findsOneWidget);
    final name = tester.getRect(fieldOf('Name'));
    expect(name.bottom, lessThanOrEqualTo(tester.getRect(save).top));
    expect(name.top, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);
  });
}
