import 'dart:async';

import 'package:coffee_diary/core/ui/choice_sheet.dart';
import 'package:coffee_diary/core/ui/setting_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('bool value renders a switch and toggles', (tester) async {
    bool? changed;
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<bool>(
          title: 'Haptics',
          icon: Icons.vibration,
          value: true,
          labelOf: (v) => '$v',
          onChanged: (v) => changed = v,
        ),
      ),
    );
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);
    expect(find.byIcon(Icons.vibration), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(changed, isFalse);
  });

  testWidgets('enum value shows label and choice sheet returns option', (
    tester,
  ) async {
    ThemeMode? changed;
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<ThemeMode>(
          title: 'Theme',
          value: ThemeMode.system,
          options: ThemeMode.values,
          labelOf: (m) => 'label-${m.name}',
          onChanged: (v) => changed = v,
        ),
      ),
    );
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('label-system'), findsOneWidget);
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<ThemeMode>), findsNWidgets(3));
    await tester.tap(find.text('label-dark'));
    await tester.pumpAndSettle();
    expect(changed, ThemeMode.dark);
    expect(find.byType(RadioListTile<ThemeMode>), findsNothing);
  });

  testWidgets('re-picking the current value does not call onChanged', (
    tester,
  ) async {
    var calls = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<ThemeMode>(
          title: 'Theme',
          value: ThemeMode.system,
          options: ThemeMode.values,
          labelOf: (m) => m.name,
          onChanged: (_) => calls++,
        ),
      ),
    );
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(RadioListTile<ThemeMode>),
        matching: find.text('system'),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('dismissing the sheet returns null', (tester) async {
    ThemeMode? changed;
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<ThemeMode>(
          title: 'Theme',
          value: ThemeMode.system,
          options: ThemeMode.values,
          labelOf: (m) => m.name,
          onChanged: (v) => changed = v,
        ),
      ),
    );
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(changed, isNull);
    expect(find.byType(RadioListTile<ThemeMode>), findsNothing);
  });

  testWidgets('off-preset value is listed in sorted order', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<int>(
          title: 'Low stock',
          value: 75,
          options: const [25, 50, 100],
          labelOf: (v) => '$v g',
          onChanged: (_) {},
        ),
      ),
    );
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    final tiles = tester
        .widgetList<RadioListTile<int>>(find.byType(RadioListTile<int>))
        .map((t) => t.value)
        .toList();
    expect(tiles, [25, 50, 75, 100]);
  });

  testWidgets('showChoiceSheet does not duplicate a listed selection', (
    tester,
  ) async {
    late BuildContext ctx;
    await pumpApp(
      tester,
      Builder(
        builder: (c) {
          ctx = c;
          return const Scaffold();
        },
      ),
    );
    unawaited(
      showChoiceSheet<int>(
        context: ctx,
        title: 't',
        options: const [1, 2],
        selected: 2,
        labelOf: (v) => '$v',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<int>), findsNWidgets(2));
  });

  group('nullable option', () {
    Future<List<int?>> open(
      WidgetTester tester,
      void Function(int?) onChanged, {
      int? value = 50,
      List<int?> options = const [null, 25, 50],
    }) async {
      await pumpApp(
        tester,
        Scaffold(
          body: SettingTile<int?>(
            title: 'Low stock',
            value: value,
            options: options,
            labelOf: (v) => v == null ? 'Off' : '$v g',
            onChanged: onChanged,
          ),
        ),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      return tester
          .widgetList<RadioListTile<int?>>(find.byType(RadioListTile<int?>))
          .map((t) => t.value)
          .toList();
    }

    testWidgets('picking the null option calls onChanged(null)', (
      tester,
    ) async {
      final calls = <int?>[];
      await open(tester, calls.add);
      await tester.tap(find.widgetWithText(RadioListTile<int?>, 'Off'));
      await tester.pumpAndSettle();
      expect(calls, [null]);
    });

    testWidgets('dismissing does not call onChanged', (tester) async {
      var calls = 0;
      await open(tester, (_) => calls++, value: null);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(calls, 0);
    });

    testWidgets('off-preset value goes before the first larger element, '
        'others keep their order', (tester) async {
      final order = await open(
        tester,
        (_) {},
        value: 60,
        options: const [25, null, 100, 200],
      );
      expect(order, [25, null, 60, 100, 200]);
    });
  });

  test('non-bool tile without options asserts', () {
    expect(
      () => SettingTile<int>(
        title: 't',
        value: 1,
        labelOf: (v) => '$v',
        onChanged: (_) {},
      ),
      throwsAssertionError,
    );
  });
}
