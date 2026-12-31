import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/recovery/set_aside.dart';
import 'package:flutter_test/flutter_test.dart';

// Plain test(): reads the Android project files (R16 review, ADR-0053).
const _xml = 'android/app/src/main/res/xml';

String _read(String path) => File(path).readAsStringSync();

/// The `path` of every `<exclude domain="file" .../>` inside [section].
List<String> _fileExcludes(String xml, String section) {
  final body = RegExp(
    '<$section>(.*?)</$section>',
    dotAll: true,
  ).firstMatch(xml)?.group(1);
  expect(body, isNotNull, reason: '<$section> missing');
  return [
    for (final m in RegExp(
      r'<exclude\s+domain="file"\s+path="([^"]+)"\s*/>',
    ).allMatches(body!))
      m.group(1)!,
  ];
}

void main() {
  const state = FileBackupStateStore.fileName;
  final wanted = [state, '$state.tmp'];

  test('backup_rules.xml keeps the backup state out of Auto Backup', () {
    expect(
      _fileExcludes(_read('$_xml/backup_rules.xml'), 'full-backup-content'),
      containsAll(wanted),
    );
  });

  test('data_extraction_rules.xml excludes it from cloud and transfer', () {
    final xml = _read('$_xml/data_extraction_rules.xml');
    for (final section in ['cloud-backup', 'device-transfer']) {
      expect(_fileExcludes(xml, section), containsAll(wanted), reason: section);
    }
  });

  test('a diary set aside stays out of the cloud backup only', () {
    const aside = '$setAsideFolder/';
    final xml = _read('$_xml/data_extraction_rules.xml');
    expect(
      _fileExcludes(_read('$_xml/backup_rules.xml'), 'full-backup-content'),
      contains(aside),
    );
    expect(_fileExcludes(xml, 'cloud-backup'), contains(aside));
    expect(_fileExcludes(xml, 'device-transfer'), isNot(contains(aside)));
  });

  test('the manifest application references both rule files', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    final app = RegExp('<application[^>]*>').firstMatch(manifest)!.group(0)!;
    expect(app, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      app,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });
}
