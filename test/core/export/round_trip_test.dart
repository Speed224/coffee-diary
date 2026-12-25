import 'dart:io';

import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('export, replace-import, export is byte-identical', () async {
    final source = createTestDb();
    await Fixtures(source).everything();
    final first = await exportText(source, settings: nonDefaultSettings);
    expect(first, contains('Kivu Washed'));
    expect(
      first,
      contains(
        '"bloomPourGrams":40.5,"pours":[{"startMs":40000,"endMs":65000,'
        '"grams":70.0},',
      ),
    );
    expect(first, contains('"bloomPourEndMs":10000'));
    expect(
      first,
      contains(
        '"lotId":"lot-full","grams":18.0,"removedAt":"2026-03-02T09:45:30.000Z",'
        '"reason":"Regalato"}',
      ),
    );
    expect(
      first.indexOf('"lotWithdrawals"'),
      greaterThan(first.indexOf('"lots"')),
    );
    expect(
      first.indexOf('"lotWithdrawals"'),
      lessThan(first.indexOf('"grinders"')),
    );

    // R19 (ADR-0058): key order follows the drift column order.
    expect(first, contains('"labelColor":"terracotta","favorite":true}'));
    expect(first, contains('"beverageGrams":240.5,"tdsPercent":1.38,'));
    expect(
      first,
      contains(
        '"rpmMax":1200,"burrType":"flat","burrSizeMm":63,"clickMicrons"',
      ),
    );
    expect(
      first,
      contains(
        '"clickMicrons":22.5,"clicksPerNumber":5,"clicksPerTurn":20,'
        '"dialReversed":true,"sortOrder"',
      ),
    );
    expect(
      first,
      contains(
        '"name":"Clean burrs","grinderId":"grinder-full",'
        '"intervalDays":null,"intervalGrams":5000,'
        '"lastDoneAt":"2026-03-02T09:45:30.000Z"}',
      ),
    );
    expect(
      first.indexOf('"maintenanceItems"'),
      greaterThan(first.indexOf('"grinders"')),
    );
    expect(
      first.indexOf('"maintenanceItems"'),
      lessThan(first.indexOf('"waters"')),
    );

    final target = createTestDb();
    await replaceWith(target, first);
    final second = await exportText(
      target,
      settings: await TestTransfer(target).stored(),
    );
    expect(second, first);
    expect(await TestTransfer(target).stored(), nonDefaultSettings);
  });

  test('export, merge-import into an empty database, export is identical', () async {
    final source = createTestDb();
    await Fixtures(source).everything();
    final first = await exportText(source, settings: nonDefaultSettings);

    final target = createTestDb();
    final plan = await planOf(target, first);
    await Importer(
      target,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.merge);
    // Merge keeps the device settings; export with the file's to compare data.
    final second = await exportText(target, settings: nonDefaultSettings);
    expect(second, first);
    expect(await TestTransfer(target).stored(), isNot(nonDefaultSettings));
  });

  test('the same file through a ZIP (DataTransfer) round-trips too', () async {
    final source = createTestDb();
    await Fixtures(source).everything();
    final sourceTransfer = TestTransfer(source)..settings = nonDefaultSettings;
    final zip = await sourceTransfer.transfer.buildBackup(
      dir: Directory('${sourceTransfer.temp.path}/backup'),
    );
    expect(zip.path, endsWith('coffee-diary-${_stamp()}.zip'));

    final target = createTestDb();
    final targetTransfer = TestTransfer(target);
    final plan = await targetTransfer.transfer.readImport(zip);
    await targetTransfer.transfer.applyImport(plan, ImportMode.replace);
    expect(
      await exportText(target, settings: nonDefaultSettings),
      await exportText(source, settings: nonDefaultSettings),
    );
  });

  test(
    'the CSV of the source and of the imported database are identical',
    () async {
      final source = createTestDb();
      await Fixtures(source).everything();
      final target = createTestDb();
      await replaceWith(target, await exportText(source));

      final l10n = lookupAppLocalizations(const Locale('en'));
      final a = await TestTransfer(source).transfer.buildBrewsCsv(l10n);
      final b = await TestTransfer(target).transfer.buildBrewsCsv(l10n);
      expect(b.readAsBytesSync(), a.readAsBytesSync());
      expect(a.readAsStringSync().split('\r\n').length, greaterThan(3));
    },
  );
}

String _stamp() {
  final t = exportClock.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}';
}
