import 'dart:io';

import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/launch.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/recovery/diary_recovery.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_file_transfer.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

/// Answers with [result], or throws [error] when set.
class _FakeRecovery extends DiaryRecovery {
  _FakeRecovery(this.result, Directory dir)
    : super(documents: dir, support: dir);

  final OpenedDiary result;
  Object? error = StateError('still broken');
  final List<String> calls = [];

  Future<OpenedDiary> _answer(String call) async {
    calls.add(call);
    final e = error;
    if (e != null) throw e;
    return result;
  }

  @override
  Future<OpenedDiary> open() => _answer('open');

  @override
  Future<OpenedDiary> startOver() => _answer('startOver');

  @override
  Future<OpenedDiary> restore(File backup) => _answer('restore');
}

void main() {
  late _FakeRecovery recovery;
  late FakeFileTransfer files;
  late int opened;

  Future<void> pump(WidgetTester tester) async {
    usePhoneView(tester);
    final dir = createTestDir();
    recovery = _FakeRecovery((
      db: createTestDb(),
      settings: const AppSettings(),
    ), dir);
    files = FakeFileTransfer();
    opened = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(const AppSettings()),
          fileTransferProvider.overrideWithValue(files),
          tempDirProvider.overrideWithValue(() async => dir),
        ],
        child: RecoveryApp(
          recovery: recovery,
          error: StateError('first error'),
          onOpened: (_) => opened++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Opens the details, the last row: scrolled clear of the SnackBar and the
  /// floating button.
  Future<void> openDetails(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(find.text(label), 100);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tap(tester, label);
  }

  testWidgets('retry: says when it fails again, opens when it works', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Can’t open your diary'), findsOneWidget);
    await tap(tester, 'Try again');
    expect(find.text('It still doesn’t open.'), findsOneWidget);
    await openDetails(tester, 'Error details');
    expect(find.textContaining('still broken'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    recovery.error = null;
    await tap(tester, 'Try again');
    expect(opened, 1);
  });

  testWidgets('start from scratch asks first; a failure is explained and the '
      'page stays usable', (tester) async {
    await pump(tester);
    await tap(tester, 'Start from scratch');
    await tap(tester, 'Cancel');
    expect(recovery.calls, isEmpty);

    await tap(tester, 'Start from scratch');
    await tap(tester, 'Start');
    expect(find.text('Can’t create a new diary'), findsOneWidget);
    expect(opened, 0);

    recovery.error = null;
    await tap(tester, 'Start from scratch');
    await tap(tester, 'Start');
    expect(opened, 1);
  });

  testWidgets('restore: a cancelled picker does nothing, a wrong file says '
      'the data is safe, a good one opens', (tester) async {
    await pump(tester);
    await tap(tester, 'Restore a backup');
    expect(recovery.calls, isEmpty);

    files.pick = File('x.zip');
    recovery.error = const ImportException(ImportProblem.notBackup);
    await tap(tester, 'Restore a backup');
    expect(find.textContaining('Your data is where it was'), findsOneWidget);
    await tap(tester, 'OK');
    expect(find.text('Can’t open your diary'), findsOneWidget);

    recovery.error = null;
    await tap(tester, 'Restore a backup');
    expect(opened, 1);
  });

  testWidgets('fits a phone in Italian at large text', (tester) async {
    tester.platformDispatcher
      ..localesTestValue = const [Locale('it')]
      ..textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pump(tester);
    expect(tester.takeException(), isNull);
    await openDetails(tester, 'Dettagli dell’errore');
    expect(find.textContaining('first error'), findsOneWidget);
  });

  testWidgets('launch shows this page, then the app once the diary opens', (
    tester,
  ) async {
    final dir = createTestDir();
    final recovery = _FakeRecovery((
      db: createTestDb(),
      settings: const AppSettings(),
    ), dir);
    await launch(recovery, dir);
    await tester.pumpAndSettle();
    expect(find.byType(RecoveryApp), findsOneWidget);

    recovery.error = null;
    await tap(tester, 'Try again');
    expect(find.byType(CoffeeDiaryApp), findsOneWidget);
    expect(find.byType(RecoveryApp), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
