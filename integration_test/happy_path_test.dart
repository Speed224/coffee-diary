// The TESTING.md happy path on the real app: add a coffee and a bag, brew with
// the timer, rate, see the stock go down, then export and check the file.
//
// It reuses the widget-test helpers and a fake files channel, so it also runs
// headless with `flutter test integration_test/happy_path_test.dart`.
// To run it on a device or emulator (`flutter test integration_test -d <id>`),
// add `integration_test: {sdk: flutter}` to dev_dependencies and call
// `IntegrationTestWidgetsFlutterBinding.ensureInitialized()` first in `main`.
import 'dart:convert';

import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers/brew_ui.dart';
import '../test/helpers/data_ui.dart';
import '../test/helpers/equipment_ui.dart';
import '../test/helpers/fake_file_transfer.dart';
import '../test/helpers/pump_app.dart';
import '../test/helpers/rating_ui.dart';
import '../test/helpers/temp_dir.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  testWidgets('coffee + bag, brew with timer, rate, stock down, export', (
    tester,
  ) async {
    final files = FakeFileTransfer();
    final root = createTestDir();
    final rig = await BrewRig.pump(
      tester,
      overrides: [
        fileTransferProvider.overrideWithValue(files),
        tempDirProvider.overrideWithValue(() async => root),
        supportDirProvider.overrideWithValue(() async => root),
      ],
    );

    // Coffee with its first bag.
    await tapNavDestination(tester, 'Stock');
    await tapText(tester, 'Add coffee');
    await typeInto(tester, 'Name', 'Yirgacheffe');
    await typeInto(tester, 'Weight', '250');
    await tapSave(tester);
    expect(find.text('250 of 250 g left'), findsOneWidget);

    // A V60 brew with the timer.
    await goBack(tester);
    await tapNavDestination(tester, 'Diary');
    await rig.openNewBrew();
    await rig.pick('Coffee', 'Yirgacheffe');
    await rig.type('Dose', '18');
    await rig.type('Water', '300');
    await rig.runV60();
    await tester.pumpAndSettle();
    await rig.save();
    final brew = await rig.onlyBrew();
    expect(brew.doseGrams, 18);

    // Rate it.
    await tapAndSettle(tester, find.byTooltip('Rate'));
    await tapScore(tester, 'Overall', 8);
    await tapSave(tester);
    expect(find.text('8/10'), findsOneWidget);

    // The stock went down by the dose.
    await tapNavDestination(tester, 'Stock');
    expect(find.text('232 of 250 g left'), findsOneWidget);

    // Export the backup and read it back.
    await tapNavDestination(tester, 'Settings');
    await tester.scrollUntilVisible(find.text('Backup & export'), 200);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tapText(tester, 'Backup & export');
    await tapText(tester, 'Export backup');
    await tester.tap(find.text('Share…'));
    await untilIdle(tester);
    final json = jsonDecode(
      await dataJsonOf(tester, files.shared.single),
    ) as Map<String, dynamic>;
    expect(rowsOf(json, 'coffees'), hasLength(1));
    expect(rowsOf(json, 'lots'), hasLength(1));
    expect(rowsOf(json, 'brews'), hasLength(1));
    expect(rowsOf(json, 'ratings'), hasLength(1));
    expect(rowsOf(json, 'ratings').single['overall'], 8);
    expect(rowsOf(json, 'brews').single['doseGrams'], 18);
  });
}
