import 'dart:async';

import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _saveError = 'Couldn’t save. Try again.';

/// Home screen with a button that pushes [page], so back navigation works.
Widget _host(Widget Function(BuildContext) page) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: page)),
        child: const Text('open'),
      ),
    ),
  ),
);

Future<void> _open(
  WidgetTester tester,
  Widget Function(BuildContext) page,
) async {
  await pumpApp(tester, _host(page));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

/// Taps Save and returns the uncaught errors it raised (an `Error` from
/// `onSave` is rethrown by the page, so it reaches the zone).
Future<List<Object>> _tapSaveCatching(WidgetTester tester) async {
  final errors = <Object>[];
  await runZonedGuarded(() => _tapSave(tester), (e, _) => errors.add(e));
  return errors;
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

Widget _field({String label = 'Name', String? Function(String?)? validator}) =>
    TextFormField(
      decoration: InputDecoration(labelText: label),
      validator: validator,
    );

bool _saveEnabled(WidgetTester tester) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
    .enabled;

void main() {
  group('FormPage validation', () {
    testWidgets('validates every field, even those scrolled out of view', (
      tester,
    ) async {
      usePhoneView(tester);
      final visited = <int>[];
      var saved = 0;
      await _open(
        tester,
        (_) => FormPage(
          title: 'Long form',
          onSave: () async => saved++,
          children: [
            for (var i = 0; i < 25; i++)
              _field(
                label: 'Field $i',
                validator: (v) {
                  visited.add(i);
                  return i == 24 ? 'bad last' : null;
                },
              ),
          ],
        ),
      );
      await _tapSave(tester);
      expect(visited.toSet(), {for (var i = 0; i < 25; i++) i});
      expect(saved, 0);
      expect(tester.takeException(), isNull);
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('onSave runs once all fields are valid', (tester) async {
      var saved = 0;
      await _open(
        tester,
        (_) => FormPage(
          title: 'Form',
          onSave: () async => saved++,
          children: [_field()],
        ),
      );
      await _tapSave(tester);
      expect(saved, 1);
    });
  });

  group('FormPage saving', () {
    testWidgets('dragging the form dismisses the keyboard', (tester) async {
      usePhoneView(tester);
      await _open(
        tester,
        (_) => FormPage(
          title: 'Form',
          onSave: () async {},
          children: [
            _field(),
            for (var i = 0; i < 20; i++) const SizedBox(height: 80),
          ],
        ),
      );
      expect(
        tester
            .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
            .keyboardDismissBehavior,
        ScrollViewKeyboardDismissBehavior.onDrag,
      );
      await tester.showKeyboard(find.byType(TextFormField));
      await tester.pump();
      final focus = FocusManager.instance;
      expect(focus.primaryFocus?.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('an Exception in onSave resets saving and shows a snackbar', (
      tester,
    ) async {
      var calls = 0;
      await _open(
        tester,
        (_) => FormPage(
          title: 'Form',
          onSave: () async {
            calls++;
            throw Exception('boom');
          },
          children: [_field()],
        ),
      );
      await _tapSave(tester);
      expect(find.text(_saveError), findsOneWidget);
      expect(_saveEnabled(tester), isTrue);
      expect(tester.takeException(), isNull);
      await _tapSave(tester); // can retry
      expect(calls, 2);
    });

    testWidgets('Save is disabled while onSave is running', (tester) async {
      final gate = Completer<void>();
      await _open(
        tester,
        (_) => FormPage(
          title: 'Form',
          onSave: () => gate.future,
          children: [_field()],
        ),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      expect(_saveEnabled(tester), isFalse);
      gate.complete();
      await tester.pumpAndSettle();
      expect(_saveEnabled(tester), isTrue);
    });
  });

  group('FormPage guardDiscard', () {
    Widget guarded(
      BuildContext _, {
      FormPageController? controller,
      Future<void> Function()? onSave,
    }) => FormPage(
      title: 'Guarded',
      guardDiscard: true,
      controller: controller,
      onSave: onSave ?? () async {},
      children: [
        _field(),
        if (controller != null)
          TextButton(
            onPressed: controller.markDirty,
            child: const Text('external edit'),
          ),
      ],
    );

    testWidgets('no prompt when nothing changed', (tester) async {
      await _open(tester, guarded);
      await _back(tester);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Guarded'), findsNothing);
    });

    testWidgets('typing makes back ask; Keep editing stays, Discard leaves', (
      tester,
    ) async {
      await _open(tester, guarded);
      await tester.enterText(find.byType(TextFormField), 'x');
      await tester.pump();
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Guarded'), findsOneWidget);
      await _back(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Guarded'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('controller.markDirty also makes back ask', (tester) async {
      final controller = FormPageController();
      await _open(tester, (c) => guarded(c, controller: controller));
      await tester.tap(find.text('external edit'));
      await tester.pump();
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
    });

    testWidgets('without guardDiscard edits never prompt', (tester) async {
      await _open(
        tester,
        (_) =>
            FormPage(title: 'Free', onSave: () async {}, children: [_field()]),
      );
      await tester.enterText(find.byType(TextFormField), 'x');
      await tester.pump();
      await _back(tester);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Free'), findsNothing);
    });

    testWidgets('onSave popping the page does not prompt', (tester) async {
      await _open(
        tester,
        (c) => guarded(c, onSave: () async => Navigator.of(c).pop()),
      );
      await tester.enterText(find.byType(TextFormField), 'x');
      await tester.pump();
      await _tapSave(tester);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Guarded'), findsNothing);
    });

    testWidgets('a failed save keeps the page dirty', (tester) async {
      await _open(
        tester,
        (c) => guarded(c, onSave: () async => throw Exception('boom')),
      );
      await tester.enterText(find.byType(TextFormField), 'x');
      await tester.pump();
      await _tapSave(tester);
      expect(find.text(_saveError), findsOneWidget);
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
    });

    testWidgets('an Error in onSave restores the guard and re-enables Save', (
      tester,
    ) async {
      var calls = 0;
      await _open(
        tester,
        (c) => guarded(
          c,
          onSave: () async {
            calls++;
            throw RangeError.value(5, 'totalMs');
          },
        ),
      );
      await tester.enterText(find.byType(TextFormField), 'x');
      await tester.pump();
      expect(await _tapSaveCatching(tester), [isA<RangeError>()]);
      expect(_saveEnabled(tester), isTrue);
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(await _tapSaveCatching(tester), [isA<RangeError>()]); // retry
      expect(calls, 2);
    });

    testWidgets('an Error on a clean form leaves it clean', (tester) async {
      await _open(
        tester,
        (c) => guarded(c, onSave: () async => throw StateError('x')),
      );
      expect(await _tapSaveCatching(tester), [isA<StateError>()]);
      expect(_saveEnabled(tester), isTrue);
      await _back(tester);
      expect(find.text('Discard changes?'), findsNothing);
    });
  });
}
