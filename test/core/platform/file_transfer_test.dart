import 'dart:io';

import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('coffee_diary/files');
  const transfer = ChannelFileTransfer();
  const at = BackupLocation(ref: 'ref-1', label: 'Drive · b.zip');
  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    reply = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final r = reply(call);
      if (r is PlatformException) throw r;
      return r;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('share and saveAs send the documented arguments', () async {
    await transfer.share(File('/x/a.zip'), mimeType: 'application/zip');
    reply = (_) => true;
    final saved = await transfer.saveAs(
      File('/x/a.zip'),
      fileName: 'b.zip',
      mimeType: 'application/zip',
    );
    expect(saved, isTrue);
    expect(calls.map((c) => c.method), ['share', 'saveAs']);
    expect(calls[0].arguments, {
      'path': '/x/a.zip',
      'mimeType': 'application/zip',
    });
    expect(calls[1].arguments, {
      'path': '/x/a.zip',
      'fileName': 'b.zip',
      'mimeType': 'application/zip',
    });
  });

  test('cancelled picks are false and null', () async {
    expect(
      await transfer.saveAs(File('a'), fileName: 'a', mimeType: 'x'),
      isFalse,
    );
    expect(await transfer.openFile(), isNull);
    expect(
      await transfer.chooseBackupLocation(fileName: 'a.zip', folderName: 'F'),
      isNull,
    );
  });

  test('openFile wraps the path in a File', () async {
    reply = (_) => '/cache/imports/import.bin';
    expect((await transfer.openFile())!.path, '/cache/imports/import.bin');
  });

  test('chooseBackupLocation reads ref and label', () async {
    reply = (_) => {'ref': 'content://x', 'label': 'Drive · a.zip'};
    final location = await transfer.chooseBackupLocation(
      fileName: 'a.zip',
      folderName: 'F',
    );
    expect(location!.ref, 'content://x');
    expect(location.label, 'Drive · a.zip');
    expect(calls.single.arguments, {
      'fileName': 'a.zip',
      'folderName': 'F',
      'target': 'folder',
    });

    calls.clear();
    await transfer.chooseBackupLocation(
      fileName: 'a.zip',
      folderName: 'F',
      target: BackupTarget.drive,
    );
    expect((calls.single.arguments as Map)['target'], 'drive');
  });

  test('backupTargets maps names, always has folder', () async {
    reply = (_) => ['drive', 'folder', 'unknown'];
    expect(await transfer.backupTargets(), BackupTarget.values.toSet());
    reply = (_) => ['drive'];
    expect(await transfer.backupTargets(), BackupTarget.values.toSet());
    reply = (_) => <Object?>[];
    expect(await transfer.backupTargets(), {BackupTarget.folder});
    reply = (_) => throw MissingPluginException();
    expect(await transfer.backupTargets(), {BackupTarget.folder});
  });

  test('notPersistable becomes BackupLocationRejected', () async {
    reply = (_) => PlatformException(code: 'notPersistable');
    expect(
      transfer.chooseBackupLocation(fileName: 'a.zip', folderName: 'F'),
      throwsA(isA<BackupLocationRejected>()),
    );
  });

  test('other platform errors propagate', () async {
    reply = (_) => PlatformException(code: 'busy');
    expect(
      transfer.openFile(),
      throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'busy')),
    );
  });

  test('writeBackup maps status and a refreshed ref keeps the label', () async {
    reply = (_) => {'status': 'ok', 'ref': 'ref-2'};
    final r = await transfer.writeBackup(at, File('/x/a.zip'));
    expect(r.status, BackupWriteStatus.ok);
    expect(r.refreshed!.ref, 'ref-2');
    expect(r.refreshed!.label, at.label);
    expect(calls.single.arguments, {'path': '/x/a.zip', 'ref': 'ref-1'});

    reply = (_) => {'status': 'unavailable'};
    final gone = await transfer.writeBackup(at, File('a'));
    expect(gone.status, BackupWriteStatus.unavailable);
    expect(gone.refreshed, isNull);

    reply = (_) => {'status': 'surprise'};
    expect(
      (await transfer.writeBackup(at, File('a'))).status,
      BackupWriteStatus.failed,
    );
  });

  test('background work passes the task id; null ids are skipped', () async {
    reply = (_) => 42;
    expect(await transfer.beginBackgroundWork(), 42);
    await transfer.endBackgroundWork(42);
    await transfer.endBackgroundWork(null);
    expect(calls.map((c) => c.method), [
      'beginBackgroundWork',
      'endBackgroundWork',
    ]);
    expect(calls.last.arguments, {'id': 42});
  });

  test('a missing handler is not swallowed', () async {
    messenger.setMockMethodCallHandler(channel, null);
    expect(transfer.openFile(), throwsA(isA<MissingPluginException>()));
  });
}
