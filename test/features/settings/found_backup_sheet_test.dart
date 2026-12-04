import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/settings/ui/backup_status.dart';
import 'package:coffee_diary/features/settings/ui/found_backup_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, MaterialApp, Scaffold, TextButton;

import '../../helpers/pump_kit.dart';

void main() {
  const plan = ImportPlan(
    sourceSchemaVersion: 5,
    exportedAt: null,
    appVersion: null,
    settings: AppSettings(),
    rows: {},
  );
  final modified = DateTime.utc(2026, 11, 20, 9, 30);

  Widget sheet({
    ImportPlan? plan,
    ImportException? problem,
    Handedness hand = Handedness.right,
  }) => ProviderScope(
    overrides: [
      initialSettingsProvider.overrideWithValue(AppSettings(handedness: hand)),
    ],
    child: FoundBackupSheet(
      texts: foundBackupTexts(lookupAppLocalizations(const Locale('en')), null),
      modified: modified,
      size: 48200,
      plan: plan,
      problem: problem,
    ),
  );

  testWidgets('shows date, size, counts and both choices', (tester) async {
    await pumpKit(tester, sheet(plan: plan));
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.folderFoundTitle), findsOneWidget);
    expect(find.textContaining('48 KB'), findsOneWidget);
    expect(find.text(l10n.importCountCoffees(0)), findsNothing);
    expect(find.textContaining(l10n.importCountCoffees(0)), findsOneWidget);
    expect(find.text(l10n.driveFoundRestore), findsOneWidget);
    expect(find.text(l10n.driveFoundReplace), findsOneWidget);
  });

  for (final hand in Handedness.values) {
    testWidgets('actions and texts sit at the edge-safe margin ($hand)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // No kit padding: the sheet's own margins are measured from the edge.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: sheet(plan: plan, hand: hand),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        tester.getRect(find.text(l10n.folderFoundTitle)).left,
        closeTo(Spacing.edgeSafe, 0.01),
      );
      for (final finder in [
        find.byType(FilledButton),
        find.byType(TextButton),
      ]) {
        final r = tester.getRect(finder);
        final left = r.left;
        final right = 360 - r.right;
        switch (hand) {
          case Handedness.left:
            expect(left, closeTo(Spacing.edgeSafe, 0.01), reason: '$finder');
          case Handedness.right:
            expect(right, closeTo(Spacing.edgeSafe, 0.01), reason: '$finder');
          case Handedness.centerLeft || Handedness.centerRight:
            expect(
              left,
              greaterThanOrEqualTo(Spacing.edgeSafe - 0.01),
              reason: '$finder',
            );
            expect(
              right,
              greaterThanOrEqualTo(Spacing.edgeSafe - 0.01),
              reason: '$finder',
            );
        }
      }
    });
  }

  testWidgets('an unreadable file shows the reason and only Replace', (
    tester,
  ) async {
    await pumpKit(
      tester,
      sheet(problem: const ImportException(ImportProblem.notBackup)),
    );
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.importErrorNotBackup), findsOneWidget);
    expect(find.text(l10n.driveFoundRestore), findsNothing);
    expect(find.text(l10n.driveFoundReplace), findsOneWidget);
  });

  test('formatBytes: whole KB below a megabyte, MB with one decimal', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(formatBytes(l10n, 'en', 0), '1 KB');
    expect(formatBytes(l10n, 'en', 48200), '48 KB');
    expect(formatBytes(l10n, 'en', 2540000), '2.5 MB');
    expect(
      formatBytes(lookupAppLocalizations(const Locale('it')), 'it', 2540000),
      '2,5 MB',
    );
  });
}
