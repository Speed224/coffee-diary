import 'package:coffee_diary/core/ui/choice_sheet.dart';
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

    testWidgets('dismissing returns null', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, isNull);
    });

    testWidgets('search filters the list, case-insensitively', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      await tester.enterText(find.byType(TextField), 'ET');
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Gamma'), findsNothing);
    });

    testWidgets('no search field unless searchable', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out, searchable: false);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no add tile without onCreate', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out);
      await tester.enterText(find.byType(TextField), 'Zzz');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsNothing);
    });

    testWidgets('add tile creates a custom value and returns it', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      final created = <String>[];
      await _openSingle(
        tester,
        out,
        onCreate: (text) async {
          created.add(text);
          return 'new:$text';
        },
      );
      expect(find.byIcon(Icons.add), findsNothing); // nothing typed yet
      await tester.enterText(find.byType(TextField), '  Delta ');
      await tester.pumpAndSettle();
      expect(find.text('Add “Delta”'), findsOneWidget);
      await tester.tap(find.text('Add “Delta”'));
      await tester.pumpAndSettle();
      expect(created, ['Delta']);
      expect(out.value?.value, 'new:Delta');
    });

    testWidgets('add tile is hidden on an exact match, any case', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), 'bETA');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsNothing);
      await tester.enterText(find.byType(TextField), 'Bet');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsOneWidget);
    });

    testWidgets('blank text offers no add tile', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsNothing);
    });

    testWidgets('an off-list selection is still shown', (tester) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out, selected: 'Custom');
      expect(find.text('Custom'), findsOneWidget);
    });
  });

  group('showMultiChoiceSheet', () {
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

    testWidgets('a long list on a 360x640 phone leaves a barrier strip', (
      tester,
    ) async {
      usePhoneView(tester);
      final out = _Out<List<String>>();
      await _openMulti(
        tester,
        out,
        selected: const ['Option 1'],
        options: [for (var i = 0; i < 40; i++) 'Option $i'],
      );
      expect(tester.getTopLeft(find.text('Pick many')).dy, greaterThan(60));
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, ['Option 1']);
    });

    testWidgets('closing with no change returns the initial selection', (
      tester,
    ) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.value, ['Beta']);
    });

    testWidgets('deselecting everything returns an empty list', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.value, isEmpty);
    });

    testWidgets('dismiss keeps the ticks (never a cancel)', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tap(find.text('Gamma'));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, ['Beta', 'Gamma']);
    });

    testWidgets('swipe down returns the ticks', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tap(find.text('Alpha'));
      await tester.drag(find.text('Pick many'), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, ['Alpha', 'Beta']);
    });

    testWidgets('Back returns the ticks', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, isEmpty);
    });

    testWidgets('no Done button, but a drag handle', (tester) async {
      await _openMulti(tester, _Out<List<String>>());
      expect(find.text('Done'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
        isTrue,
      );
    });

    testWidgets('created value is selected and the sheet stays open', (
      tester,
    ) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), 'Delta');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add “Delta”'));
      await tester.pumpAndSettle();
      expect(find.text('Pick many'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'Delta'),
            )
            .value,
        isTrue,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.value, ['Beta', 'Delta']);
    });
  });

  group('choice sheet layout and errors', () {
    testWidgets('single: search and add tile sit below the list', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await _openSingle(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), 'Gam');
      await tester.pumpAndSettle();
      final lastOption = tester.getBottomLeft(find.text('Gamma')).dy;
      final addTile = tester.getTopLeft(find.text('Add “Gam”')).dy;
      final search = tester.getTopLeft(find.byType(TextField)).dy;
      expect(addTile, greaterThan(lastOption));
      expect(search, greaterThan(addTile));
    });

    testWidgets('multi: the search field is the bottom row', (tester) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), 'Gam');
      await tester.pumpAndSettle();
      final lastOption = tester.getBottomLeft(find.text('Gamma')).dy;
      final addTile = tester.getTopLeft(find.text('Add “Gam”')).dy;
      final search = tester.getTopLeft(find.byType(TextField)).dy;
      expect(addTile, greaterThan(lastOption));
      expect(search, greaterThan(addTile));
      expect(
        tester.getBottomLeft(find.byType(TextField)).dy,
        lessThanOrEqualTo(tester.getBottomLeft(find.byType(BottomSheet)).dy),
      );
    });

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

    testWidgets('multi: onCreate throwing keeps the sheet and selection', (
      tester,
    ) async {
      final out = _Out<List<String>>();
      await _openMulti(
        tester,
        out,
        onCreate: (_) async => throw Exception('db down'),
      );
      await failCreate(tester);
      expectErrorVisibleAndUsable(tester);
      expect(find.text('Pick many'), findsOneWidget);
      expect(out.done, isFalse);

      await tester.enterText(find.byType(TextField), 'Delt');
      await tester.pumpAndSettle();
      expect(errorInSheet(), findsNothing);
    });
  });

  group('showPickSheet and iconOf', () {
    Future<void> openPick(
      WidgetTester tester,
      _Out<({String? value})?> out, {
      IconData Function(String?)? iconOf,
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
                  iconOf: iconOf,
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

    testWidgets('has no radios and returns the pick', (tester) async {
      final out = _Out<({String? value})?>();
      await openPick(tester, out);
      expect(find.byType(Radio<String?>), findsNothing);
      expect(find.byType(RadioListTile<String?>), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(out.value!.value, 'Beta');
    });

    testWidgets('the null option is a real pick, not a dismissal', (
      tester,
    ) async {
      final out = _Out<({String? value})?>();
      await openPick(tester, out);
      await tester.tap(find.text('Nothing'));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, isNotNull);
      expect(out.value!.value, isNull);
    });

    testWidgets('dismissing returns null', (tester) async {
      final out = _Out<({String? value})?>();
      await openPick(tester, out);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.done, isTrue);
      expect(out.value, isNull);
    });

    testWidgets('iconOf renders an icon per option in a pick sheet', (
      tester,
    ) async {
      await openPick(
        tester,
        _Out<({String? value})?>(),
        iconOf: (s) => s == null ? Icons.block : Icons.star,
      );
      expect(find.byIcon(Icons.star), findsNWidgets(2));
      expect(find.byIcon(Icons.block), findsOneWidget);
    });

    testWidgets('iconOf renders in single and multi sheets', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showChoiceSheet<String>(
                    context: context,
                    title: 'Single',
                    options: const ['A', 'B'],
                    selected: 'A',
                    labelOf: (s) => s,
                    iconOf: (_) => Icons.star,
                  ),
                  child: const Text('single'),
                ),
                TextButton(
                  onPressed: () => showMultiChoiceSheet<String>(
                    context: context,
                    title: 'Multi',
                    options: const ['A', 'B'],
                    selected: const ['A'],
                    labelOf: (s) => s,
                    iconOf: (_) => Icons.favorite,
                  ),
                  child: const Text('multi'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('single'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.star), findsNWidgets(2));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.text('multi'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite), findsNWidgets(2));
    });
  });

  group('multi sheet layout and subtitles', () {
    testWidgets('with a 300 dp keyboard the search field is above it', (
      tester,
    ) async {
      usePhoneView(tester);
      final out = _Out<List<String>>();
      await _openMulti(tester, out);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final height =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(
        tester.getBottomLeft(find.byType(TextField)).dy,
        lessThanOrEqualTo(height - 300),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a created value is returned when the sheet is dismissed', (
      tester,
    ) async {
      final out = _Out<List<String>>();
      await _openMulti(tester, out, onCreate: (t) async => t);
      await tester.enterText(find.byType(TextField), 'Delta');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add “Delta”'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(out.value, ['Beta', 'Delta']);
    });

    testWidgets('showPickSheet subtitleOf adds a wrapping second line', (
      tester,
    ) async {
      final out = _Out<({String value})?>();
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => out.value = await showPickSheet<String>(
                context: context,
                title: 'Where?',
                options: const ['drive', 'folder'],
                labelOf: (s) => s.toUpperCase(),
                iconOf: (_) => Icons.folder_outlined,
                subtitleOf: (s) => s == 'drive'
                    ? 'A rather long hint that has to wrap onto more than one '
                          'line on a narrow phone screen without overflowing'
                    : null,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('A rather long hint'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('FOLDER'));
      await tester.pumpAndSettle();
      expect(out.value?.value, 'folder');
    });
  });
}
