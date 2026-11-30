import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/photo_field.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/equipment_ui.dart';

/// Phone-size (360x640) checks for the photo entry points of Stock and the
/// coffee form.

const _screen = Size(360, 640);

Finder get _camera => find.byTooltip('Add coffee from photo');
Finder get _add => find.widgetWithText(FloatingActionButton, 'Add coffee');

void main() {
  group('Stock camera button', () {
    for (final hand in Handedness.values) {
      testWidgets('${hand.name}: stacked above Add coffee, same side', (
        tester,
      ) async {
        final rig = CoffeePhotoRig(tester);
        await rig.open(settings: AppSettings(handedness: hand));
        await rig.seed('Only one');

        final camera = tester.getRect(_camera);
        final add = tester.getRect(_add);
        expect(camera.bottom, lessThan(add.top)); // stacked above
        expect(add.top - camera.bottom, closeTo(Spacing.m, 1));
        switch (hand) {
          case Handedness.left:
            expect(camera.left, closeTo(add.left, 1));
            expect(add.left, closeTo(Spacing.m, 1));
          case Handedness.center:
            expect(camera.center.dx, closeTo(add.center.dx, 1));
            expect(add.center.dx, closeTo(_screen.width / 2, 1));
          case Handedness.right:
            expect(camera.right, closeTo(add.right, 1));
            expect(add.right, closeTo(_screen.width - Spacing.m, 1));
        }
        expect(_camera.hitTestable(), findsOneWidget);
      });
    }

    testWidgets('the last card can be scrolled above the buttons', (
      tester,
    ) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open();
      for (var i = 0; i < 8; i++) {
        await rig.seed('Coffee $i', photo: i == 7);
      }
      await tester.fling(find.byType(ListView), const Offset(0, -3000), 3000);
      await tester.pumpAndSettle();

      // The list order is not the point: the lowest card must clear the FABs.
      final last = tester.getRect(find.byType(Card).last);
      expect(last.bottom, lessThanOrEqualTo(tester.getRect(_camera).top));
      expect(Sizes.fabStackClearance, greaterThanOrEqualTo(144));
    });

    testWidgets('Italian tooltip', (tester) async {
      final rig = CoffeePhotoRig(tester);
      await rig.open(settings: const AppSettings(locale: Locale('it')));
      expect(find.byTooltip('Aggiungi un caffè da una foto'), findsOneWidget);
    });
  });

  for (final (name, locale, words) in [
    (
      'EN',
      const Locale('en'),
      [
        'View photo',
        'Take a photo',
        'Choose from gallery',
        'Read the label',
        'Remove photo',
      ],
    ),
    (
      'IT',
      const Locale('it'),
      [
        'Guarda la foto',
        'Scatta una foto',
        'Scegli dalla galleria',
        'Leggi l’etichetta',
        'Rimuovi la foto',
      ],
    ),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('$name ${mode.name}: form with a photo and its menu', (
        tester,
      ) async {
        final rig = CoffeePhotoRig(tester);
        await rig.open(
          settings: AppSettings(locale: locale, themeMode: mode),
        );
        final id = await rig.seed('Snap', photo: true);
        await goTo(tester, AppRoutes.coffeeEdit(id));

        expect(tester.takeException(), isNull);
        final field = tester.getRect(find.byType(PhotoField));
        expect(field.width, lessThanOrEqualTo(_screen.width));
        expect(field.height, lessThanOrEqualTo(PhotoField.maxHeight));
        expect(find.byType(TextFormField), findsWidgets); // fields follow it

        await tester.tap(find.byType(PhotoField));
        await tester.pumpAndSettle();
        for (final word in words) {
          expect(find.text(word).hitTestable(), findsOneWidget, reason: word);
          expect(
            tester.getRect(find.text(word)).bottom,
            lessThan(_screen.height),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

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
