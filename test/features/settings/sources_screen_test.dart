import 'dart:async';

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('Online sources: a tap edits, so the row menu has Remove but '
      'no Edit (record menu rule)', (tester) async {
    usePhoneView(tester);
    await pumpCoffeeDiary(tester);
    unawaited(
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .push(AppRoutes.sources),
    );
    await tester.pumpAndSettle();
    expect(find.text('Online sources'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(find.text(defaultSourceName));
    await tester.pumpAndSettle();
    expect(find.text('Edit source'), findsOneWidget);
  });
}
