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

  testWidgets('disabled rows ignore taps', (tester) async {
    final changes = <Object>[];
    await pumpApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            SettingTile<bool>(
              title: 'Switch',
              value: true,
              enabled: false,
              onChanged: changes.add,
            ),
            SettingTile<int>(
              title: 'Choice',
              value: 1,
              options: const [1, 2],
              labelOf: (v) => 'v$v',
              enabled: false,
              onChanged: changes.add,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Switch'));
    await tester.tap(find.text('Choice'));
    await tester.pumpAndSettle();
    expect(find.text('v2'), findsNothing, reason: 'no sheet');
    expect(changes, isEmpty);
  });
}
