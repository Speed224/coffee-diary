import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:coffee_diary/core/ui/field_pair.dart';
import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:coffee_diary/core/ui/keyboard_save_bar.dart';
import 'package:coffee_diary/core/ui/number_field.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/step_slider_field.dart';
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
  testWidgets('keyboard open: one tap saves, Close keyboard only ends the '
      'editing; closed, Save floats again', (tester) async {
    var saves = 0;
    await _pumpWithKeyboard(
      tester,
      FormPage(
        title: 'Form',
        onSave: () async => saves++,
        children: [TextFormField(key: const Key('a'))],
      ),
    );
    final save = find.byTooltip('Save');
    final close = find.byTooltip('Close keyboard');
    // Field, then bar, then keyboard: nothing covers anything.
    final bar = tester.getRect(find.byType(KeyboardSaveBar));
    expect(
      tester.getRect(find.byType(TextFormField)).bottom,
      lessThanOrEqualTo(bar.top),
    );
    expect(bar.bottom, _screen.height - _keyboard);
    expect(bar.height, lessThanOrEqualTo(80));

    await tester.tap(find.byKey(const Key('a')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(close);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_focused(tester, const Key('a')), isFalse);
    expect(saves, 0);

    await tester.tap(find.byKey(const Key('a')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 500));
    expect(saves, 1);
    expect(_focused(tester, const Key('a')), isFalse);

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    expect(close, findsNothing);
  });

  testWidgets('number fields: Done closes the keyboard, Next only moves to '
      'the field beside', (tester) async {
    await pumpApp(
      tester,
      FormPage(
        title: 'Form',
        onSave: () async {},
        children: const [
          FieldPair(
            NumberField(key: Key('a'), label: 'A'),
            NumberField(key: Key('b'), label: 'B'),
          ),
          NumberField(key: Key('c'), label: 'C'),
        ],
      ),
    );
    TextInputAction? action(String key) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(EditableText),
          ),
        )
        .textInputAction;
    expect(action('a'), TextInputAction.next);
    expect(action('c'), TextInputAction.done);
    await tester.tap(find.byKey(const Key('a')));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(_focused(tester, const Key('b')), isTrue);
    await tester.testTextInput.receiveAction(action('b')!);
    await tester.pump();
    for (final key in ['a', 'b', 'c']) {
      expect(_focused(tester, Key(key)), isFalse);
    }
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

  group('the first tap while editing only ends the editing', () {
    // Both platforms where the tap lands on a text field: iOS and Android
    // route text-field taps differently. The rest (FormPage's recognizer and
    // tap-up-outside action) is the same code on both: Android only.
    const platforms = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    });

    Future<void> focusA(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('a')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_focused(tester, const Key('a')), isTrue);
    }

    Future<void> pumpEditing(
      WidgetTester tester,
      List<Widget> more, {
      Future<void> Function()? onSave,
      bool keyboard = true,
    }) async {
      final page = FormPage(
        title: 'Form',
        onSave: onSave ?? () async {},
        children: [
          TextFormField(key: const Key('a')),
          ...more,
        ],
      );
      if (keyboard) {
        await _pumpWithKeyboard(tester, page);
      } else {
        await pumpApp(tester, page);
      }
      await focusA(tester);
    }

    Future<void> tapOnce(WidgetTester tester, Finder target) async {
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('tapping inside the focused field keeps editing', (
      tester,
    ) async {
      await pumpEditing(tester, [TextFormField(key: const Key('b'))]);
      await tapOnce(tester, find.byKey(const Key('a')));
      expect(_focused(tester, const Key('a')), isTrue);
    }, variant: platforms);

    testWidgets('another field: the first tap unfocuses, the second focuses '
        'it', (tester) async {
      await pumpEditing(tester, [TextFormField(key: const Key('b'))]);
      await tapOnce(tester, find.byKey(const Key('b')));
      expect(_focused(tester, const Key('a')), isFalse);
      expect(_focused(tester, const Key('b')), isFalse);
      // Nothing is being edited: the focus went back to the page scope.
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      await tapOnce(tester, find.byKey(const Key('b')));
      expect(_focused(tester, const Key('b')), isTrue);
    }, variant: platforms);

    testWidgets('a picker: the first tap opens no sheet; the second does and '
        'closing it does not refocus the field', (tester) async {
      await pumpEditing(tester, [
        ChoicePickerField<int>(
          label: 'Picker',
          options: const [1, 2],
          selected: 1,
          labelOf: (v) => 'Option $v',
          onChanged: (_) {},
        ),
      ]);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(find.text('Option 2'), findsNothing);
      expect(_focused(tester, const Key('a')), isFalse);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Option 2'));
      await tester.pumpAndSettle();
      expect(find.text('Option 2'), findsNothing);
      expect(_focused(tester, const Key('a')), isFalse);
    });

    testWidgets('a switch: the first tap does not toggle it', (tester) async {
      var on = false;
      await pumpEditing(tester, [
        StatefulBuilder(
          builder: (context, setState) =>
              Switch(value: on, onChanged: (v) => setState(() => on = v)),
        ),
      ]);
      await tapOnce(tester, find.byType(Switch));
      expect(on, isFalse);
      expect(_focused(tester, const Key('a')), isFalse);
      await tapOnce(tester, find.byType(Switch));
      expect(on, isTrue);
    });

    testWidgets('keyboard hidden (Android Back keeps the focus): the first '
        'tap acts and still ends the editing', (tester) async {
      var on = false;
      await pumpEditing(keyboard: false, tester, [
        StatefulBuilder(
          builder: (context, setState) =>
              Switch(value: on, onChanged: (v) => setState(() => on = v)),
        ),
      ]);
      await tapOnce(tester, find.byType(Switch));
      expect(on, isTrue);
      expect(_focused(tester, const Key('a')), isFalse);
    });

    testWidgets('a slider: a held first press neither moves it nor keeps '
        'editing; the second press moves it', (tester) async {
      double? value = 10;
      await pumpEditing(tester, [
        StatefulBuilder(
          builder: (context, setState) => StepSliderField(
            label: 'Grind',
            value: value,
            scale: const GrindScale(min: 0, max: 40, step: 1),
            format: (v) => '$v',
            onChanged: (v) => setState(() => value = v),
          ),
        ),
      ]);
      // Slider moves on tap-down at the press timeout (100 ms), before the
      // arena is decided: hold past it.
      Future<void> press() async {
        final slider = tester.getRect(find.byType(Slider));
        final gesture = await tester.startGesture(
          slider.centerRight - const Offset(40, 0),
        );
        await tester.pump(const Duration(milliseconds: 150));
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await press();
      expect(value, 10);
      expect(_focused(tester, const Key('a')), isFalse);
      await press();
      expect(value, greaterThan(30));
    });

    testWidgets('Save acts on the first tap, once', (tester) async {
      var saves = 0;
      // A field can keep focus with the keyboard hidden (Android Back).
      await pumpEditing(
        tester,
        const [],
        keyboard: false,
        onSave: () async => saves++,
      );
      await tapOnce(tester, find.byTooltip('Save'));
      expect(saves, 1);
      expect(_focused(tester, const Key('a')), isFalse);
    });

    testWidgets('custom actions (the timer bar) act on the first tap and end '
        'the editing', (tester) async {
      var taps = 0;
      await _pumpWithKeyboard(
        tester,
        FormPage(
          title: 'Form',
          onSave: () async {},
          actions: (context, save) =>
              TextButton(onPressed: () => taps++, child: const Text('Mark')),
          children: [TextFormField(key: const Key('a'))],
        ),
      );
      await focusA(tester);
      await tapOnce(tester, find.text('Mark'));
      expect(taps, 1);
      expect(_focused(tester, const Key('a')), isFalse);
    });

    testWidgets('Back acts on the first tap', (tester) async {
      await pumpApp(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FormPage(
                  title: 'Form',
                  onSave: () async {},
                  children: [TextFormField(key: const Key('a'))],
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await focusA(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(FormPage), findsNothing);
    });

    testWidgets('a drag scrolls the form', (tester) async {
      await pumpEditing(tester, [
        for (var i = 0; i < 12; i++) TextFormField(key: Key('f$i')),
      ]);
      final scroll = find.byType(Scrollable).first;
      final before = tester.state<ScrollableState>(scroll).position.pixels;
      await tester.drag(find.byKey(const Key('f1')), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(scroll).position.pixels,
        greaterThan(before),
      );
      expect(_focused(tester, const Key('f1')), isFalse);
    });
  });
}
