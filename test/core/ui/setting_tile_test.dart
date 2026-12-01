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
}
