import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:coffee_diary/core/ui/name_form_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

typedef _Saved = ({String name, String? notes});

Future<void> _open(
  WidgetTester tester,
  List<_Saved> saved, {
  bool withNotes = true,
  String? initialName,
  String? initialNotes,
  String? Function(String)? nameError,
  List<Widget> children = const [],
  FormPageController? controller,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NameFormPage(
                title: 'Grinder form',
                nameLabel: 'Name',
                withNotes: withNotes,
                initialName: initialName,
                initialNotes: initialNotes,
                nameError: nameError,
                controller: controller,
                children: children,
                onSave: (name, notes) async =>
                    saved.add((name: name, notes: notes)),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('phone size: a blank name shows Required and does not save', (
    tester,
  ) async {
    usePhoneView(tester);
    final saved = <_Saved>[];
    await _open(tester, saved);
    await _save(tester);
    expect(find.text('Required'), findsOneWidget);
    expect(saved, isEmpty);
    // Save is enabled again.
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('onSave gets the trimmed name and null for blank notes', (
    tester,
  ) async {
    final saved = <_Saved>[];
    await _open(tester, saved);
    await tester.enterText(_field('Name'), '  Niche  ');
    await tester.enterText(_field('Notes'), '   ');
    await _save(tester);
    expect(saved, [(name: 'Niche', notes: null)]);
  });
}
