import 'package:coffee_diary/core/ui/help_hint.dart';
import 'package:coffee_diary/core/ui/setting_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

const _long = 'Replaces one backup file a few minutes after each change.';

void main() {
  testWidgets('HelpHint: the short line shows, "?" opens the long text', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const HelpHint(short: 'One file.', title: 'Auto backup', body: _long),
    );
    expect(find.text('One file.'), findsOneWidget);
    expect(find.text(_long), findsNothing);
    await tester.tap(find.byTooltip('More info'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Auto backup'), findsOneWidget);
    expect(find.text(_long), findsOneWidget);
  });

  testWidgets('SettingTile help: "?" opens the sheet, the switch stays', (
    tester,
  ) async {
    final changes = <bool>[];
    await pumpKit(
      tester,
      Material(
        child: SettingTile<bool>(
          title: 'Auto backup',
          subtitle: 'One file.',
          help: _long,
          value: true,
          onChanged: changes.add,
        ),
      ),
    );
    await tester.tap(find.byTooltip('More info'));
    await tester.pumpAndSettle();
    expect(find.text(_long), findsOneWidget);
    expect(changes, isEmpty);
  });
}
