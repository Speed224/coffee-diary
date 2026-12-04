import 'package:coffee_diary/core/ui/record_actions.dart';
import 'package:coffee_diary/features/stock/ui/widgets/bag_history_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

Widget _tile({
  String title = 'Removed 18 g · Gave it away',
  VoidCallback? onTap,
  List<EntityAction> actions = const [],
}) => BagHistoryTile(
  leading: const Icon(Icons.remove_circle_outline),
  title: title,
  at: DateTime.utc(2026, 3, 5, 9, 30),
  onTap: onTap,
  actions: actions,
);

void main() {
  testWidgets('shows title and local date and time; taps', (tester) async {
    var taps = 0;
    await pumpKit(tester, _tile(onTap: () => taps++));
    expect(find.text('Removed 18 g · Gave it away'), findsOneWidget);
    final local = DateTime.utc(2026, 3, 5, 9, 30).toLocal();
    final hm =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    expect(find.textContaining(hm), findsOneWidget);
    expect(find.byType(RecordActionsButton), findsNothing);
    await tester.tap(find.byType(ListTile));
    expect(taps, 1);
  });

  testWidgets('actions: three dots and long press open the same menu', (
    tester,
  ) async {
    var deleted = 0;
    final actions = [
      EntityAction(
        label: 'Delete',
        icon: Icons.delete_outline,
        onSelected: (_) async => deleted++,
      ),
    ];
    await pumpKit(tester, _tile(actions: actions));
    await tester.tap(find.byType(RecordActionsButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    await tester.longPress(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsOneWidget);
  });

  for (final locale in [const Locale('en'), const Locale('it')]) {
    testWidgets('long text wraps at 2x (${locale.languageCode})', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _tile(
          title: 'Tolti 18 g · Regalato a un amico che passava di qui ieri',
          actions: [EntityAction(label: 'Delete', onSelected: (_) async {})],
        ),
        locale: locale,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
