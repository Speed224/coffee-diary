import 'package:coffee_diary/core/ui/chips_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Set<String> selected,
  required List<Set<String>> log,
  bool multiple = false,
  bool iconOnly = false,
  Set<String> locked = const {},
  IconData Function(String)? iconOf,
}) async {
  var current = selected;
  await pumpApp(
    tester,
    Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => ChipsField<String>(
          label: 'Pick',
          options: const ['a', 'b', 'c'],
          selected: current,
          multiple: multiple,
          iconOnly: iconOnly,
          locked: locked,
          iconOf: iconOf,
          helperText: 'Helper',
          labelOf: (s) => 'Label $s',
          onChanged: (v) {
            log.add(v);
            setState(() => current = v);
          },
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('semanticOf adds a semantic label to a chip', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      Scaffold(
        body: ChipsField<String>(
          label: 'Pick',
          options: const ['a', 'b'],
          selected: const {},
          onChanged: (_) {},
          labelOf: (s) => 'Label $s',
          semanticOf: (s) => s == 'a' ? 'New: Label a' : null,
        ),
      ),
    );
    expect(find.bySemanticsLabel('New: Label a'), findsOneWidget);
    expect(find.bySemanticsLabel('Label b'), findsOneWidget);
    handle.dispose();
  });
  _allowNoneTests();
  testWidgets('single mode: tap selects only the tapped option', (
    tester,
  ) async {
    final log = <Set<String>>[];
    await _pump(tester, selected: {'a'}, log: log);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.text('Pick'), findsOneWidget);
    expect(find.text('Helper'), findsOneWidget);
    await tester.tap(find.text('Label b'));
    await tester.pumpAndSettle();
    expect(log, [
      {'b'},
    ]);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Label b'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Label a'))
          .selected,
      isFalse,
    );
  });

  testWidgets('single mode: tapping the selected chip keeps the selection', (
    tester,
  ) async {
    final log = <Set<String>>[];
    await _pump(tester, selected: {'a'}, log: log);
    await tester.tap(find.text('Label a'));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
  });

  testWidgets('multiple mode: toggles on and off', (tester) async {
    final log = <Set<String>>[];
    await _pump(tester, selected: {'a'}, log: log, multiple: true);
    expect(find.byType(FilterChip), findsNWidgets(3));
    await tester.tap(find.text('Label b'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Label a'));
    await tester.pumpAndSettle();
    expect(log, [
      {'a', 'b'},
      {'b'},
    ]);
  });

  testWidgets('a locked chip is on and cannot be toggled', (tester) async {
    final log = <Set<String>>[];
    await _pump(
      tester,
      selected: {'b'},
      log: log,
      multiple: true,
      locked: {'a'},
    );
    final chip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Label a'),
    );
    expect(chip.selected, isTrue);
    expect(chip.onSelected, isNull);
    await tester.tap(find.text('Label a'));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
  });

  for (final multiple in [false, true]) {
    testWidgets('iconOnly (multiple: $multiple) hides text, keeps tooltip and '
        'semantics', (tester) async {
      final log = <Set<String>>[];
      await _pump(
        tester,
        selected: {'a'},
        log: log,
        multiple: multiple,
        iconOnly: true,
        iconOf: (_) => Icons.star,
      );
      expect(find.text('Label a'), findsNothing);
      expect(find.byIcon(Icons.star), findsNWidgets(3));
      expect(find.byTooltip('Label b'), findsOneWidget);
      expect(find.bySemanticsLabel('Label b'), findsWidgets);
      await tester.tap(find.byTooltip('Label b'));
      await tester.pumpAndSettle();
      expect(log, isNotEmpty);
    });
  }

  testWidgets('with icons and text, the icon is the avatar', (tester) async {
    await _pump(tester, selected: {'a'}, log: [], iconOf: (_) => Icons.star);
    expect(find.text('Label a'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNWidgets(3));
  });
}

void _allowNoneTests() {
  testWidgets('allowNone: tapping the selected single chip clears it', (
    tester,
  ) async {
    final log = <Set<String>>[];
    var current = {'a'};
    await pumpApp(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ChipsField<String>(
            label: 'Pick',
            options: const ['a', 'b'],
            selected: current,
            allowNone: true,
            iconOf: (s) => s == 'b' ? Icons.add : null,
            labelOf: (s) => 'Label $s',
            onChanged: (v) {
              log.add(v);
              setState(() => current = v);
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Label a'));
    await tester.pump();
    expect(log.single, isEmpty);
    await tester.tap(find.text('Label b'));
    await tester.pump();
    expect(log.last, {'b'});
    // The chip with an icon keeps it; the other has no avatar.
    expect(find.byIcon(Icons.add), findsOneWidget);
  });
}
