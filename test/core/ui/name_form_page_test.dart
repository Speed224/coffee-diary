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

  testWidgets('a whitespace-only name is required too', (tester) async {
    final saved = <_Saved>[];
    await _open(tester, saved);
    await tester.enterText(_field('Name'), '   ');
    await _save(tester);
    expect(find.text('Required'), findsOneWidget);
    expect(saved, isEmpty);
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

  testWidgets('notes are passed trimmed-to-null only when blank', (
    tester,
  ) async {
    final saved = <_Saved>[];
    await _open(tester, saved, initialName: 'Old', initialNotes: 'burrs');
    expect(find.text('burrs'), findsOneWidget);
    await _save(tester);
    expect(saved.single.name, 'Old');
    expect(saved.single.notes, 'burrs');
  });

  testWidgets('notes field is hidden when withNotes is false', (tester) async {
    await _open(tester, <_Saved>[], withNotes: false);
    expect(_field('Notes'), findsNothing);
    expect(_field('Name'), findsOneWidget);
  });

  testWidgets('nameError text is shown and blocks saving', (tester) async {
    final saved = <_Saved>[];
    await _open(
      tester,
      saved,
      nameError: (n) => n.toLowerCase() == 'washed' ? 'Already exists' : null,
    );
    await tester.enterText(_field('Name'), ' Washed ');
    await _save(tester);
    expect(find.text('Already exists'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.enterText(_field('Name'), 'Honey');
    await _save(tester);
    expect(saved.single.name, 'Honey');
  });

  testWidgets('nameError is not asked for a blank name', (tester) async {
    var asked = 0;
    await _open(
      tester,
      <_Saved>[],
      nameError: (n) {
        asked++;
        return 'bad';
      },
    );
    await _save(tester);
    expect(asked, 0);
    expect(find.text('Required'), findsOneWidget);
  });

  testWidgets('leaving with edits asks to discard; without edits it does not', (
    tester,
  ) async {
    await _open(tester, <_Saved>[]);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('open'), findsOneWidget);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Name'), 'x');
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Grinder form'), findsOneWidget);
  });

  testWidgets('children sit between the name and the notes', (tester) async {
    await _open(tester, <_Saved>[], children: const [Text('extra field')]);
    final name = tester.getTopLeft(_field('Name')).dy;
    final extra = tester.getTopLeft(find.text('extra field')).dy;
    final notes = tester.getTopLeft(_field('Notes')).dy;
    expect(extra, greaterThan(name));
    expect(notes, greaterThan(extra));
  });

  testWidgets('the controller marks the form dirty for the discard guard', (
    tester,
  ) async {
    final controller = FormPageController();
    await _open(tester, <_Saved>[], controller: controller);
    controller.markDirty();
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
  });
}
