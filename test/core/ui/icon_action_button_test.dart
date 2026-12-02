import 'package:coffee_diary/core/ui/icon_action_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

void main() {
  for (final (locale, name) in [('en', 'Save'), ('it', 'Salva')]) {
    testWidgets('Save is the floppy disk alone, named "$name" ($locale)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await pumpKit(
        tester,
        Center(child: IconActionButton.save(onPressed: () => taps++)),
        locale: Locale(locale),
      );
      expect(find.byIcon(saveIcon), findsOneWidget);
      // The standard 48 dp Save keeps the standard icon (pills: 32).
      expect(tester.getSize(find.byIcon(saveIcon)), const Size.square(24));
      expect(find.text(name), findsNothing, reason: 'no text label');
      expect(find.byTooltip(name), findsOneWidget);
      // The button itself carries the name (screen readers).
      expect(
        tester.getSemantics(find.byType(IconButton)),
        isSemantics(tooltip: name, isButton: true),
      );
      final size = tester.getSize(find.byType(IconButton));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      await tester.tap(find.byTooltip(name));
      expect(taps, 1);
      semantics.dispose();
    });
  }

  testWidgets('AddFab is "+" alone, named by its label', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpKit(
      tester,
      Scaffold(
        floatingActionButton: AddFab(label: 'Add bag', onPressed: () {}),
      ),
    );
    expect(find.byIcon(addIcon), findsOneWidget);
    expect(find.text('Add bag'), findsNothing);
    expect(find.byTooltip('Add bag'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(FloatingActionButton)),
      isSemantics(tooltip: 'Add bag', isButton: true),
    );
    expect(
      tester.getSize(find.byType(FloatingActionButton)).shortestSide,
      greaterThanOrEqualTo(48),
    );
    semantics.dispose();
  });
}
