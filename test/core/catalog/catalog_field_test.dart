import 'package:coffee_diary/core/catalog/catalog_field.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Future<List<List<String>>> _open(WidgetTester tester) async {
  final calls = <List<String>>[];
  await pumpApp(
    tester,
    Scaffold(
      body: CatalogField(
        kind: CatalogKind.variety,
        selectedIds: const [],
        onChanged: calls.add,
      ),
    ),
  );
  await tester.tap(find.byType(InkWell).first);
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('a multi sheet closed without a change does not call onChanged', (
    tester,
  ) async {
    usePhoneView(tester);
    final calls = await _open(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('ticking and dismissing reports the new ids once', (
    tester,
  ) async {
    usePhoneView(tester);
    final calls = await _open(tester);
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(calls.single, hasLength(1));
  });

  testWidgets('ticking then unticking is not a change', (tester) async {
    usePhoneView(tester);
    final calls = await _open(tester);
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });
}
