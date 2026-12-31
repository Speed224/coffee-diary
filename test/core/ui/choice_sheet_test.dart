import 'package:coffee_diary/core/ui/choice_sheet.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// Result holder so tests can read what the sheet returned.
class _Out<T> {
  T? value;
  bool done = false;
}

Future<void> _openSingle(
  WidgetTester tester,
  _Out<({String value})?> out, {
  List<String> options = const ['Alpha', 'Beta', 'Gamma'],
  String selected = 'Alpha',
  bool searchable = true,
  Future<String> Function(String)? onCreate,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            out.value = await showChoiceSheet<String>(
              context: context,
              title: 'Pick one',
              options: options,
              selected: selected,
              labelOf: (s) => s,
              searchable: searchable,
              onCreate: onCreate,
            );
            out.done = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _openMulti(
  WidgetTester tester,
  _Out<List<String>> out, {
  List<String> selected = const ['Beta'],
  List<String> options = const ['Alpha', 'Beta', 'Gamma'],
  Future<String> Function(String)? onCreate,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            out.value = await showMultiChoiceSheet<String>(
              context: context,
              title: 'Pick many',
              options: options,
              selected: selected,
              labelOf: (s) => s,
              searchable: true,
              onCreate: onCreate,
            );
            out.done = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('showChoiceSheet', () {
    testWidgets('lists options and returns the tapped one', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      expect(find.text('Pick one'), findsOneWidget);
      expect(find.byType(RadioListTile<String>), findsNWidgets(3));
      await tester.tap(find.text('Gamma'));
      await tester.pumpAndSettle();
      expect(out.value?.value, 'Gamma');
      expect(find.text('Pick one'), findsNothing);
    });

    // A radio never reports its own value again: the sheet stayed open and
    // the tap did nothing (found walking the brew form, round 8).
    testWidgets('tapping the current choice closes the sheet with it', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      expect(find.text('Pick one'), findsNothing);
      expect(out.value?.value, 'Alpha');
    });
  });

  group('showMultiChoiceSheet', () {
    testWidgets('a swipe down closes it and keeps the ticks', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tap(find.text('Gamma'));
      await tester.pump();
      await tester.fling(find.text('Pick many'), const Offset(0, 400), 2000);
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, ['Beta', 'Gamma']);
    });

    testWidgets(
      'select, deselect and a barrier tap return the selection in order',
      (tester) async {
        final out = _Out<List<String>>();
        await _openMulti(tester, out);
        await tester.tap(find.text('Gamma'));
        await tester.tap(find.text('Beta'));
        await tester.tap(find.text('Alpha'));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(out.value, ['Alpha', 'Gamma']);
      },
    );
  });

  group('search ignores case and accents', () {
    Finder option(String label) =>
        find.widgetWithText(RadioListTile<String>, label);

    Future<void> search(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    testWidgets('"e" finds "è"; "caffe" finds "Caffè" with no add row', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(
        tester,
        out,
        options: const ['Caffè', 'Tè', 'Gamma'],
        selected: 'Gamma',
        onCreate: (s) async => s,
      );
      expect(find.text('Search or add'), findsOneWidget);

      await search(tester, 'e');
      expect(option('Caffè'), findsOneWidget);
      expect(option('Tè'), findsOneWidget);
      expect(option('Gamma'), findsNothing);
      expect(find.text('Add “e”'), findsOneWidget);

      for (final typed in ['caffe', 'CAFFÉ', ' caffè ']) {
        await search(tester, typed);
        expect(option('Caffè'), findsOneWidget, reason: typed);
        expect(find.byIcon(Icons.add), findsNothing, reason: typed);
      }
    });

    testWidgets('a sheet that cannot create keeps the search-only hint', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Search or add'), findsNothing);
    });
  });

  group('choice sheet layout and errors', () {
    Finder errorInSheet() => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Couldn’t save. Try again.'),
    );

    Future<void> failCreate(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), 'Delta');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add “Delta”'));
      await tester.pumpAndSettle();
    }

    void expectErrorVisibleAndUsable(WidgetTester tester) {
      expect(errorInSheet(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(errorInSheet().hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Add “Delta”'))
            .enabled,
        isTrue,
      );
    }

    testWidgets('onCreate throwing shows error on the sheet, stays open', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(
        tester,
        out,
        onCreate: (_) async => throw Exception('db down'),
      );
      await failCreate(tester);
      expectErrorVisibleAndUsable(tester);
      expect(find.text('Pick one'), findsOneWidget);
      expect(out.done, isFalse);

      await tester.enterText(find.byType(TextField), 'Delt');
      await tester.pumpAndSettle();
      expect(errorInSheet(), findsNothing);
    });
  });

  group('showPickSheet and leadingOf', () {
    Future<void> openPick(
      WidgetTester tester,
      _Out<({String? value})?> out, {
      Widget Function(String?)? leadingOf,
    }) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                out.value = await showPickSheet<String?>(
                  context: context,
                  title: 'Pick one',
                  options: const [null, 'Alpha', 'Beta'],
                  labelOf: (s) => s ?? 'Nothing',
                  leadingOf: leadingOf,
                );
                out.done = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('has no radios, clears the bottom, returns the pick', (
      tester,
    ) async {
      // A gesture-nav phone with rounded corners (owner round 3).
      tester.view
        ..padding = const FakeViewPadding(bottom: 72)
        ..viewPadding = const FakeViewPadding(bottom: 72);
      addTearDown(tester.view.reset);
      final out = _Out<({String? value})?>();
      await openPick(tester, out);
      final height =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final inset = 72 / tester.view.devicePixelRatio;
      expect(
        tester.getRect(find.widgetWithText(ListTile, 'Beta')).bottom,
        lessThanOrEqualTo(height - inset - Spacing.s),
      );
      expect(find.byType(Radio<String?>), findsNothing);
      expect(find.byType(RadioListTile<String?>), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(out.value!.value, 'Beta');
    });
  });
}
