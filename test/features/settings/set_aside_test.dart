import 'dart:io';

import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/recovery/set_aside.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';

void main() {
  testWidgets('a diary set aside can be saved, then deleted after a confirm', (
    t,
  ) async {
    final rig = await pumpData(t);
    final ms = DateTime(2026, 12, 31).millisecondsSinceEpoch;
    final file = File(
      '${rig.root.path}/$setAsideFolder/$ms/coffee_diary.sqlite',
    )..createSync(recursive: true);
    rig.container.invalidate(setAsideProvider);
    await untilIdle(t);
    expect(find.text('Diary set aside'), findsOneWidget);
    expect(find.textContaining('Dec 31, 2026'), findsOneWidget);

    await t.tap(find.text('Save a copy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Share…'));
    await untilIdle(t);
    expect(
      rig.files.shared.single.uri.pathSegments.last,
      startsWith('coffee-diary-copy-'),
    );

    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(file.existsSync(), isTrue);

    // The reset takes it too, and says so.
    await seeText(t, 'Reset local data');
    await t.tap(find.text('Reset local data'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue without backup'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('The diary set aside is deleted too.'),
      findsOneWidget,
    );
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, 1500));
    await t.pumpAndSettle();

    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete').last);
    await untilIdle(t);
    expect(file.existsSync(), isFalse);
    expect(find.text('Diary set aside'), findsNothing);
  });
}
