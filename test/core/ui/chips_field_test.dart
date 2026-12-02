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
  testWidgets('scroll: one sideways row that opens on the selected chip', (
    tester,
  ) async {
    final options = [for (var i = 0; i < 12; i++) 'option $i'];
    await pumpApp(
      tester,
      Scaffold(
        body: ChipsField<String>(
          label: 'Pick',
          options: options,
          selected: const {'option 10'},
          labelOf: (s) => s,
          onChanged: (_) {},
          scroll: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = tester.getRect(find.text('option 0'));
    expect(tester.getRect(find.text('option 1')).top, first.top); // one row
    final selected = tester.getRect(find.text('option 10'));
    expect(selected.left, greaterThanOrEqualTo(0));
    expect(
      selected.right,
      lessThanOrEqualTo(tester.getSize(find.byType(Scaffold)).width),
    );
    expect(first.right, lessThan(0)); // scrolled away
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
}

void _allowNoneTests() {}
