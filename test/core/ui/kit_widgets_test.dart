import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/confirm_dialog.dart';
import 'package:coffee_diary/core/ui/date_field.dart';
import 'package:coffee_diary/core/ui/empty_state.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/number_field.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/status_chip.dart';
import 'package:coffee_diary/core/utils/numbers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Widget _numberForm(
  TextEditingController c, {
  int decimals = 0,
  num? min,
  num? max,
  bool required = false,
}) => Scaffold(
  body: Form(
    child: NumberField(
      label: 'Amount',
      controller: c,
      decimals: decimals,
      min: min,
      max: max,
      required: required,
    ),
  ),
);

void main() {
  group('NumberField', () {
    testWidgets('min and max show the localized range message', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, decimals: 2, min: 0, max: 1000000));
      await tester.enterText(find.byType(TextField), '1000000,01');
      await tester.pump();
      expect(find.text('Enter a value from 0 to 1,000,000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1000000');
      await tester.pump();
      expect(find.textContaining('Enter a value'), findsNothing);
    });

    testWidgets('only a max shows the localized max message', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, max: 100));
      await tester.enterText(find.byType(TextField), '101');
      await tester.pump();
      expect(find.text('Enter 100 or less'), findsOneWidget);
    });

    testWidgets('a number too large for a double is invalid', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, max: 100));
      await tester.enterText(find.byType(TextField), '9' * 400);
      await tester.pump();
      expect(find.text('Enter a valid number'), findsOneWidget);
    });

    testWidgets('accepts , and . as decimal separators', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, decimals: 1));
      await tester.enterText(find.byType(TextField), '12,5');
      await tester.pump();
      expect(parseDecimal(c.text), 12.5);
      expect(find.text('Enter a valid number'), findsNothing);
      await tester.enterText(find.byType(TextField), '12.5');
      await tester.pump();
      expect(parseDecimal(c.text), 12.5);
      expect(find.text('Enter a valid number'), findsNothing);
    });

    testWidgets('filters out letters; whole-number fields drop separators', (
      tester,
    ) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c));
      await tester.enterText(find.byType(TextField), 'a1b,2.3');
      await tester.pump();
      expect(c.text, '123');
    });

    testWidgets('too many decimals is not a valid number', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, decimals: 1));
      await tester.enterText(find.byType(TextField), '1.25');
      await tester.pump();
      expect(find.text('Enter a valid number'), findsOneWidget);
    });

    testWidgets('required shows Required when emptied', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, required: true));
      await tester.enterText(find.byType(TextField), '5');
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('optional empty value is valid', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c));
      await tester.enterText(find.byType(TextField), '5');
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('Required'), findsNothing);
    });

    for (final (text, msg) in [
      ('0', 'Enter a value from 1 to 100'),
      ('101', 'Enter a value from 1 to 100'),
    ]) {
      testWidgets('range message for $text', (tester) async {
        final c = TextEditingController();
        addTearDown(c.dispose);
        await pumpApp(tester, _numberForm(c, min: 1, max: 100));
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        expect(find.text(msg), findsOneWidget);
      });
    }

    testWidgets('boundaries are accepted', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, min: 1, max: 100));
      for (final t in ['1', '100']) {
        await tester.enterText(find.byType(TextField), t);
        await tester.pump();
        expect(find.textContaining('Enter a value'), findsNothing);
      }
    });

    for (final (min, max, text, msg) in [
      (5, null, '4', 'Enter 5 or more'),
      (null, 5, '6', 'Enter 5 or less'),
    ]) {
      testWidgets('single-bound message: $msg', (tester) async {
        final c = TextEditingController();
        addTearDown(c.dispose);
        await pumpApp(tester, _numberForm(c, min: min, max: max));
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        expect(find.text(msg), findsOneWidget);
      });
    }

    testWidgets('messages are Italian under it', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(
        tester,
        _numberForm(c, min: 1, max: 100),
        locale: const Locale('it'),
      );
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      expect(find.text('Inserisci un valore da 1 a 100'), findsOneWidget);
    });
  });

  group('DateField', () {
    Future<void> pumpField(
      WidgetTester tester,
      List<DateTime?> changes, {
      DateTime? value,
      Locale? locale,
    }) => pumpApp(
      tester,
      Scaffold(
        body: DateField(label: 'Day', value: value, onChanged: changes.add),
      ),
      locale: locale,
    );

    testWidgets('shows the formatted date and clears it', (tester) async {
      final changes = <DateTime?>[];
      await pumpField(tester, changes, value: DateTime.utc(2026, 3, 5));
      expect(find.text('Mar 5, 2026'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(changes, [null]);
    });

    testWidgets('formats in Italian', (tester) async {
      await pumpField(
        tester,
        [],
        value: DateTime.utc(2026, 3, 5),
        locale: const Locale('it'),
      );
      expect(find.text('5 mar 2026'), findsOneWidget);
    });

    testWidgets('picking a day reports a UTC calendar date', (tester) async {
      final changes = <DateTime?>[];
      await pumpField(tester, changes, value: DateTime.utc(2026, 3, 5));
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(changes, [DateTime.utc(2026, 3, 12)]);
      expect(changes.single!.isUtc, isTrue);
    });

    testWidgets('a stored date before 2000 opens the picker (L6)', (
      tester,
    ) async {
      final changes = <DateTime?>[];
      await pumpField(tester, changes, value: DateTime.utc(1998, 5, 20));
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
    });

    testWidgets('cancelling the picker reports nothing', (tester) async {
      final changes = <DateTime?>[];
      await pumpField(tester, changes);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
    });
  });

  group('showConfirmDialog', () {
    Future<void> open(
      WidgetTester tester,
      List<bool> results, {
      String? message,
      String? cancelLabel,
      bool destructive = false,
      Locale? locale,
    }) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showConfirmDialog(
                  context: context,
                  title: 'Sure?',
                  confirmLabel: 'Yes',
                  message: message,
                  cancelLabel: cancelLabel,
                  destructive: destructive,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('without message has no body and default Cancel', (
      tester,
    ) async {
      final results = <bool>[];
      await open(tester, results);
      expect(find.text('Sure?'), findsOneWidget);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).content,
        isNull,
      );
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('with message and custom cancel label', (tester) async {
      final results = <bool>[];
      await open(tester, results, message: 'Body', cancelLabel: 'Keep');
      expect(find.text('Body'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(results, [false]);
    });

    testWidgets('dismissing by tapping the barrier is false', (tester) async {
      final results = <bool>[];
      await open(tester, results);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(results, [false]);
    });

    testWidgets('default cancel is localized', (tester) async {
      await open(tester, [], locale: const Locale('it'));
      expect(find.text('Annulla'), findsOneWidget);
    });

    testWidgets('destructive confirm uses the error colour', (tester) async {
      await open(tester, [], destructive: true);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Yes'),
      );
      final scheme = Theme.of(tester.element(find.byType(AlertDialog)))
          .colorScheme;
      expect(button.style?.backgroundColor?.resolve({}), scheme.error);
    });
  });

  group('StatusChip', () {
    testWidgets('each tone renders its label with a distinct text colour', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Column(
            children: [
              for (final t in StatusTone.values)
                StatusChip(label: 'tone-x', tone: t),
            ],
          ),
        ),
      );
      expect(find.text('tone-x'), findsNWidgets(StatusTone.values.length));
      final colors = [
        for (final chip in tester.widgetList<Chip>(find.byType(Chip)))
          chip.labelStyle!.color,
      ];
      expect(colors.toSet(), hasLength(StatusTone.values.length));
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('positive uses the tertiary role in $mode', (tester) async {
        await pumpApp(
          tester,
          const Scaffold(
            body: StatusChip(label: 'ok', tone: StatusTone.positive),
          ),
          settings: AppSettings(themeMode: mode),
        );
        final scheme = Theme.of(tester.element(find.byType(StatusChip)))
            .colorScheme;
        expect(
          tester.widget<Chip>(find.byType(Chip)).labelStyle!.color,
          scheme.tertiary,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('danger uses the error colour and neutral outline', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: Column(
            children: [
              StatusChip(label: 'd', tone: StatusTone.danger),
              StatusChip(label: 'n', tone: StatusTone.neutral),
            ],
          ),
        ),
      );
      final scheme = Theme.of(tester.element(find.text('d'))).colorScheme;
      final chips = tester.widgetList<Chip>(find.byType(Chip)).toList();
      expect(chips[0].labelStyle!.color, scheme.error);
      expect(chips[1].labelStyle!.color, scheme.onSurfaceVariant);
    });
  });

  group('EmptyState', () {
    testWidgets('without message shows only icon and title', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: EmptyState(icon: Icons.coffee, title: 'Nothing here'),
        ),
      );
      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.byIcon(Icons.coffee), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('with message and action shows both', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: EmptyState(
            icon: Icons.coffee,
            title: 'T',
            message: 'M',
            action: Text('A'),
          ),
        ),
      );
      expect(find.text('M'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    });
  });

  group('HandedActionArea as bottomNavigationBar', () {
    for (final h in Handedness.values) {
      testWidgets('body keeps a positive height for $h', (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: const SizedBox.expand(key: Key('body')),
            bottomNavigationBar: HandedActionArea(
              child: FilledButton(onPressed: () {}, child: const Text('Go')),
            ),
          ),
          handedness: h,
        );
        final body = tester.getSize(find.byKey(const Key('body')));
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(body.height, greaterThan(0));
        // The bar only takes its own height: body fills most of the screen.
        expect(body.height, greaterThan(screen.height / 2));
      });
    }
  });
}
