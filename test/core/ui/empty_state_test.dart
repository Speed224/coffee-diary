import 'package:coffee_diary/core/ui/empty_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester, {
  required double textScale,
  required VoidCallback onTap,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: EmptyState(
          icon: Icons.coffee,
          title: 'Nothing here yet, add your first coffee to get started',
          message:
              'Coffees you add will show up in this list so you can '
              'rate them and track the bags you own.',
          action: TextButton(onPressed: onTap, child: const Text('Add')),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('scrolls at 2x text instead of overflowing; action reachable', (
    tester,
  ) async {
    var taps = 0;
    await _pump(tester, textScale: 2, onTap: () => taps++);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stays vertically centred when there is room', (tester) async {
    await _pump(tester, textScale: 1, onTap: () {});
    final body = tester.getRect(find.byType(Scaffold));
    final content = tester.getRect(find.byType(Column));
    expect(content.center.dy, closeTo(body.center.dy, 1));
  });
}
