import 'package:coffee_diary/core/ui/choice_sheet.dart';
import 'package:coffee_diary/core/ui/date_field.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('PickerField shows content as filled, hint when empty', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            PickerField(
              label: 'Bag',
              onTap: () {},
              content: const Text('rich row'),
            ),
            DateField(
              label: 'Opened',
              onChanged: (_) {},
              hintText: 'First brew: 28 Nov',
              helperText: 'If empty, the first brew counts.',
            ),
          ],
        ),
      ),
    );
    expect(find.text('rich row'), findsOneWidget);
    expect(find.text('First brew: 28 Nov'), findsOneWidget);
    expect(find.text('If empty, the first brew counts.'), findsOneWidget);
  });

  testWidgets('titleOf replaces the title, labelOf still searches', (
    tester,
  ) async {
    final seen = <String, bool>{};
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showChoiceSheet<String>(
              context: context,
              title: 'Pick',
              options: const ['Alpha', 'Beta'],
              selected: 'Beta',
              labelOf: (s) => 'search $s',
              titleOf: (s, selected) {
                seen[s] = selected;
                return Text('row $s');
              },
              searchable: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(seen, {'Alpha': false, 'Beta': true});
    await tester.enterText(find.byType(TextField), 'search alp');
    await tester.pumpAndSettle();
    expect(find.text('row Alpha'), findsOneWidget);
    expect(find.text('row Beta'), findsNothing);
  });
}
