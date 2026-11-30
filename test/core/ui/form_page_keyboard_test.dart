import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:coffee_diary/core/ui/name_form_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _keyboard = 300.0;
const _screen = Size(360, 640);

Future<void> _pumpWithKeyboard(WidgetTester tester, Widget page) async {
  tester.view
    ..physicalSize = _screen
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, page);
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpAndSettle();
}

void _expectAboveKeyboard(WidgetTester tester, Finder f) {
  expect(f.hitTestable(), findsOneWidget);
  expect(
    tester.getRect(f).bottom,
    lessThanOrEqualTo(_screen.height - _keyboard),
  );
}

void main() {
  testWidgets('default Save button sits above the keyboard', (tester) async {
    await _pumpWithKeyboard(
      tester,
      FormPage(title: 'Form', onSave: () async {}, children: [TextFormField()]),
    );
    _expectAboveKeyboard(tester, find.widgetWithText(FilledButton, 'Save'));
  });

  testWidgets('custom actions sit above the keyboard', (tester) async {
    await _pumpWithKeyboard(
      tester,
      FormPage(
        title: 'Form',
        onSave: () async {},
        actions: (_, save) => Material(
          child: TextButton(onPressed: save, child: const Text('Pill')),
        ),
        children: [TextFormField()],
      ),
    );
    _expectAboveKeyboard(tester, find.text('Pill'));
  });

  testWidgets('NameFormPage Save sits above the keyboard', (tester) async {
    await _pumpWithKeyboard(
      tester,
      NameFormPage(title: 'Name', nameLabel: 'Name', onSave: (_, _) async {}),
    );
    _expectAboveKeyboard(tester, find.widgetWithText(FilledButton, 'Save'));
  });

  testWidgets('tapping outside a field unfocuses it', (tester) async {
    await pumpApp(
      tester,
      FormPage(
        title: 'Form',
        onSave: () async {},
        children: [
          TextFormField(key: const Key('f')),
          const SizedBox(height: 200),
        ],
      ),
    );
    await tester.tap(find.byKey(const Key('f')));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);
    expect(find.byType(EditableText), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await tester.tapAt(const Offset(200, 300));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
  });
}
