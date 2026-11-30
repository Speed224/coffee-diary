import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  test(
    'click and rpm units follow the plural and the locale number format',
    () {
      expect(en.unitClicks(1), '1 click');
      expect(en.unitClicks(24), '24 clicks');
      expect(en.unitClicks(24.5), '24.5 clicks');
      expect(it.unitClicks(1), '1 scatto');
      expect(it.unitClicks(24), '24 scatti');
      expect(it.unitClicks(24.5), '24,5 scatti');
      expect(en.unitRpm(1200), '1200 rpm');
      expect(it.unitRpm(1200), '1200 giri/min');
    },
  );

  test('ranges and steps use the locale number format', () {
    expect(en.grinderClickRange(0, 40.5), '0–40.5 clicks');
    expect(it.grinderClickRange(0, 40.5), '0–40,5 scatti');
    expect(it.grinderRpmRange(600, 1200), '600–1200 giri/min');
    expect(
      en.grinderRangeSteps(0.25),
      'The range must fit whole steps of 0.25',
    );
    expect(it.grinderRangeSteps(0.25), contains('0,25'));
  });

  test('splits', () {
    expect(en.brewSplit('0:35'), '+0:35');
    expect(en.brewSplitAfterLast('0:40'), '+0:40 after the last mark');
    expect(en.brewSplitEnd('0:40'), 'End +0:40');
    expect(it.brewSplitEnd('0:40'), 'Fine +0:40');
    expect(it.brewSplitNow('0:12'), '+0:12');
  });

  test('backup location and brand strings', () {
    expect(en.backupLocationChoose, 'Where should backups go?');
    expect(it.backupLocationChoose, 'Dove salvare i backup?');
    expect(en.backupTargetDrive, 'Google Drive');
    for (final l10n in [en, it]) {
      expect(l10n.backupTargetDriveHint, contains('Coffee Diary'));
      expect(l10n.backupTargetFolderHint, contains('Coffee Diary'));
      expect(l10n.backupLocationHintIos, contains('Coffee Diary'));
    }
  });
}
