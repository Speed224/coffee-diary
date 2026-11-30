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
}
