import 'package:coffee_diary/core/ui/form_page.dart';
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

bool _focused(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .focusNode
    .hasFocus;

void main() {
  testWidgets('keyboard open hides Save; closing it shows Save again', (
    tester,
  ) async {
    await _pumpWithKeyboard(
      tester,
      FormPage(title: 'Form', onSave: () async {}, children: [TextFormField()]),
    );
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(save, findsNothing);
    // The field is laid out above the keyboard (body resized by the inset).
    expect(
      tester.getRect(find.byType(TextFormField)).bottom,
      lessThanOrEqualTo(_screen.height - _keyboard),
    );
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
  });

  testWidgets('Next moves to the next field, Done on the last unfocuses', (
    tester,
  ) async {
    await pumpApp(
      tester,
      FormPage(
        title: 'Form',
        onSave: () async {},
        children: [
          TextFormField(
            key: const Key('a'),
            textInputAction: TextInputAction.next,
          ),
          TextFormField(key: const Key('b')),
        ],
      ),
    );
    await tester.tap(find.byKey(const Key('a')));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(_focused(tester, const Key('a')), isFalse);
    expect(_focused(tester, const Key('b')), isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(_focused(tester, const Key('b')), isFalse);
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
