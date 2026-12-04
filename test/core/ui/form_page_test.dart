import 'dart:async';

import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/icon_action_button.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/pump_app.dart';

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
  await tester.tap(saveButton());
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
      expect(saveEnabled(tester), isTrue);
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
      expect(saveEnabled(tester), isTrue);
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(await _tapSaveCatching(tester), [isA<RangeError>()]); // retry
      expect(calls, 2);
    });
  });

  group('FormPage floating Save (owner, round 7)', () {
    testWidgets(
      'Save floats at the hand side with no bar; follows handedness',
      (tester) async {
        usePhoneView(tester);
        final centres = <Handedness, double>{};
        for (final h in Handedness.values) {
          await pumpApp(
            tester,
            FormPage(
              key: ValueKey(h),
              title: 'Form',
              onSave: () async {},
              children: [for (var i = 0; i < 12; i++) _field(label: 'F$i')],
            ),
            handedness: h,
          );
          await tester.pumpAndSettle();
          final save = saveButton();
          expect(save, findsOneWidget);
          expect(tester.widget(save), isA<FloatingActionButton>());
          expect(find.byIcon(saveIcon), findsOneWidget);
          // No bar: nothing in the bottom slot, no frame.
          expect(find.byType(ActionBarFrame), findsNothing);
          expect(find.byType(HandedActionArea), findsNothing);
          expect(
            tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
            isNull,
          );
          final rect = tester.getRect(save);
          final width = tester.getSize(find.byType(Scaffold)).width;
          centres[h] = rect.center.dx;
          switch (h) {
            case Handedness.left:
              expect(rect.left, closeTo(Spacing.edgeSafe, 0.01));
            case Handedness.right:
              expect(rect.right, closeTo(width - Spacing.edgeSafe, 0.01));
            case Handedness.centerLeft || Handedness.centerRight:
              break;
          }
          // Scrolled to the end, the last field stays clear of the FAB.
          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -3000),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.widgetWithText(TextFormField, 'F11')).bottom,
            lessThanOrEqualTo(rect.top),
          );
        }
        expect(
          centres[Handedness.left]!,
          lessThan(centres[Handedness.centerLeft]!),
        );
        expect(
          centres[Handedness.centerLeft]!,
          lessThan(centres[Handedness.centerRight]!),
        );
        expect(
          centres[Handedness.centerRight]!,
          lessThan(centres[Handedness.right]!),
        );
      },
    );

    testWidgets('saving greys the FAB out and ignores more taps', (
      tester,
    ) async {
      final pending = Completer<void>();
      var calls = 0;
      await _open(
        tester,
        (_) => FormPage(
          title: 'Form',
          onSave: () {
            calls++;
            return pending.future;
          },
          children: [_field()],
        ),
      );
      await tester.tap(saveButton());
      await tester.pump();
      final fab = tester.widget<FloatingActionButton>(saveButton());
      expect(saveEnabled(tester), isFalse);
      expect(fab.backgroundColor, isNotNull, reason: 'a disabled look');
      await tester.tap(saveButton(), warnIfMissed: false);
      await tester.pump();
      expect(calls, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(saveEnabled(tester), isTrue);
      expect(
        tester.widget<FloatingActionButton>(saveButton()).backgroundColor,
        isNull,
      );
    });
  });
}
