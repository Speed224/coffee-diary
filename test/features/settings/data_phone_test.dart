import 'dart:async';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';

const _place = BackupLocation(ref: 'r', label: 'Drive/Coffee');

typedef _Look = ({
  String name,
  AppSettings settings,
  String importRow,
  String sheetTitle,
  String merge,
  String replace,
  String errorTitle,
  String details,
  String undoRow,
  String backupNow,
  String statusFailed,
});

_Look _look(String name, Locale? locale, ThemeMode mode) => (
  name: name,
  settings: AppSettings(locale: locale, themeMode: mode),
  importRow: locale == null ? 'Import a backup' : 'Importa un backup',
  sheetTitle: locale == null
      ? 'Import this backup?'
      : 'Importare questo backup?',
  merge: locale == null ? 'Merge' : 'Unisci',
  replace: locale == null ? 'Replace all data' : 'Sostituisci tutti i dati',
  errorTitle: locale == null
      ? 'Can’t import this file'
      : 'Impossibile importare questo file',
  details: locale == null ? 'Where: lots, lot-1' : 'Dove: lots, lot-1',
  undoRow: locale == null
      ? 'Undo the last import'
      : 'Annulla l’ultima importazione',
  backupNow: locale == null ? 'Back up now' : 'Esegui il backup ora',
  statusFailed: locale == null
      ? 'The last backup failed. It will be retried.'
      : 'L’ultimo backup non è riuscito. Verrà ritentato.',
);

final _looks = [
  _look('EN light', null, ThemeMode.light),
  _look('IT light', const Locale('it'), ThemeMode.light),
  _look('EN dark', null, ThemeMode.dark),
  _look('IT dark', const Locale('it'), ThemeMode.dark),
];

Future<void> _fillCoffee(AppDatabase db) async {
  final fx = Fixtures(db);
  await fx.lot(await fx.coffee(name: 'Ethiopia Guji'));
}

/// Scrolls the whole page down, asserting nothing overflowed on the way.
Future<void> _scrollAll(WidgetTester t) async {
  expect(t.takeException(), isNull);
  for (var i = 0; i < 4; i++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  for (final look in _looks) {
    group('phone 360x640, ${look.name}', () {
      testWidgets('data page: no location', (t) async {
        await pumpData(t, settings: look.settings);
        await _scrollAll(t);
      });

      testWidgets('data page: location ok', (t) async {
        await pumpData(
          t,
          settings: look.settings,
          state: BackupState(
            location: _place,
            auto: true,
            lastSuccessAt: DateTime.now(),
          ),
        );
        await _scrollAll(t);
        expect(find.textContaining(RegExp(r'^(Last backup|Ultimo)')), findsOne);
      });

      testWidgets('data page: error with a long location name', (t) async {
        await pumpData(
          t,
          settings: look.settings,
          state: const BackupState(
            location: BackupLocation(
              ref: 'r',
              label: 'Google Drive / My very long folder name / Coffee Diary / backups',
            ),
            auto: true,
            lastError: BackupError.unavailable,
          ),
        );
        await _scrollAll(t);
      });

      testWidgets('data page: running', (t) async {
        final gate = Completer<void>();
        final rig = await pumpData(
          t,
          settings: look.settings,
          state: const BackupState(location: _place, auto: true),
        );
        rig.files.writeGate = gate.future;
        await seeText(t, look.backupNow);
        await t.tap(find.text(look.backupNow));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
        gate.complete();
        await untilIdle(t);
        expect(t.takeException(), isNull);
      });

      testWidgets('data page: undo row, then import sheet and replace '
          'confirmation', (t) async {
        final rig = await pumpData(t, settings: look.settings);
        final file = await backupOf(t, _fillCoffee);
        rig.files.pick = file;
        await t.tap(find.text(look.importRow));
        await untilIdle(t);
        expect(find.text(look.sheetTitle), findsOneWidget);
        expect(t.takeException(), isNull);
        // Replace asks inside the sheet.
        await t.ensureVisible(find.text(look.replace));
        await t.tap(find.text(look.replace));
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextButton),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(look.sheetTitle), findsOneWidget);
        // Merge, then the undo row shows.
        await t.tap(find.text(look.merge));
        await untilIdle(t);
        await t.pump(const Duration(seconds: 6));
        await t.pumpAndSettle();
        await seeText(t, look.undoRow);
        await _scrollAll(t);
      });

      testWidgets('error dialog with details', (t) async {
        final rig = await pumpData(t, settings: look.settings);
        final json = v5Json();
        rowsOf(json, 'lots').first['coffeeId'] = 'nope';
        rig.files.pick = fileWith(json);
        await t.tap(find.text(look.importRow));
        await untilIdle(t);
        expect(find.text(look.errorTitle), findsOneWidget);
        expect(find.text(look.details), findsOneWidget);
        expect(t.takeException(), isNull);
        final size = t.getSize(find.byType(AlertDialog));
        expect(size.width, lessThanOrEqualTo(360));
        expect(size.height, lessThanOrEqualTo(640));
      });
    });
  }

  group('import sheet: handedness', () {
    for (final h in Handedness.values) {
      testWidgets('Merge sits on the ${h.name} side', (t) async {
        final rig = await pumpData(t, settings: AppSettings(handedness: h));
        rig.files.pick = await backupOf(t, _fillCoffee);
        await t.tap(find.text('Import a backup'));
        await untilIdle(t);
        final rect = t.getRect(find.widgetWithText(FilledButton, 'Merge'));
        switch (h) {
          case Handedness.left:
            expect(rect.left, closeTo(Spacing.m, 0.5));
          case Handedness.right:
            expect(rect.right, closeTo(360 - Spacing.m, 0.5));
          case Handedness.center:
            expect(rect.center.dx, closeTo(180, 0.5));
        }
        expect(rect.height, greaterThanOrEqualTo(Sizes.minTouch - 1e-6));
        expect(t.takeException(), isNull);
      });
    }
  });
}
