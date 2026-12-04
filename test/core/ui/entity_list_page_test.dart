import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/entity_list_page.dart';
import 'package:coffee_diary/core/ui/section_header.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

EntityRow _row(String id, {List<EntityAction> actions = const []}) =>
    EntityRow(id: id, title: 'Row $id', onTap: () {}, actions: actions);

Widget _page({
  List<EntitySection>? sections = const [],
  bool failed = false,
  VoidCallback? onAdd,
  String? inUseMessage,
}) => EntityListPage(
  title: 'Things',
  sections: sections,
  failed: failed,
  emptyIcon: Icons.coffee,
  emptyTitle: 'Nothing here',
  emptyMessage: 'Add one',
  addLabel: onAdd == null ? null : 'Add thing',
  onAdd: onAdd,
  inUseMessage: inUseMessage,
);

EntityAction _action(
  Future<void> Function(BuildContext) run, {
  EntityConfirm? confirm,
}) => EntityAction(label: 'Delete', onSelected: run, confirm: confirm);

Future<void> _openMenu(WidgetTester tester, String rowId) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(ValueKey(rowId)),
      matching: find.byType(PopupMenuButton<EntityAction>),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _runAction(WidgetTester tester, String rowId) async {
  await _openMenu(tester, rowId);
  await tester.tap(find.text('Delete').last);
  await tester.pumpAndSettle();
}

void main() {
  group('states', () {
    testWidgets('sections show headers and rows; empty ones are skipped', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _page(
          sections: [
            EntitySection(rows: [_row('a')]),
            EntitySection(title: 'Hidden', rows: [_row('b')]),
            const EntitySection(title: 'Skipped', rows: []),
          ],
        ),
      );
      expect(find.text('Row a'), findsOneWidget);
      expect(find.text('Row b'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.text('Skipped'), findsNothing);
      expect(find.byType(PopupMenuButton<EntityAction>), findsNothing);
    });

    // rc.7 regression: one sliver per section built a row of EVERY section
    // (the diary has a section per day: ~700 rows rebuilt on each push/pop).
    testWidgets('many sections build only the rows near the screen', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(
        tester,
        _page(
          sections: [
            for (var s = 0; s < 300; s++)
              EntitySection(
                title: 'Day $s',
                rows: [_row('$s-a'), _row('$s-b')],
              ),
          ],
        ),
      );
      expect(
        find.byType(ListTile, skipOffstage: false).evaluate().length,
        lessThan(40),
      );
      expect(
        find.byType(SectionHeader, skipOffstage: false).evaluate().length,
        lessThan(40),
      );
      await tester.scrollUntilVisible(find.text('Row 299-b'), 2000);
      expect(find.text('Day 299'), findsOneWidget);
    });
  });

  testWidgets('a row keeps its state when rows above it come and go', (
    tester,
  ) async {
    usePhoneView(tester);
    EntityRow counter(String id) => EntityRow(
      id: id,
      title: 'Row $id',
      onTap: () {},
      trailing: _Counter(key: ValueKey('c$id')),
    );
    await pumpApp(
      tester,
      _page(
        sections: [
          EntitySection(rows: [counter('b')]),
        ],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('cb')));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    await pumpApp(
      tester,
      _page(
        sections: [
          EntitySection(rows: [counter('a'), counter('b')]),
        ],
      ),
    );
    expect(find.text('1'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('cb')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await pumpApp(
      tester,
      _page(
        sections: [
          EntitySection(rows: [counter('b')]),
        ],
      ),
    );
    expect(find.text('1'), findsOneWidget);
  });

  // One test over every handedness (a pump each), not four copies.
  testWidgets('add button follows handedness', (tester) async {
    usePhoneView(tester);
    for (final h in Handedness.values) {
      var added = 0;
      await pumpApp(
        tester,
        _page(
          sections: [
            EntitySection(rows: [_row('a')]),
          ],
          onAdd: () => added++,
        ),
        handedness: h,
      );
      final fab = tester.getRect(find.byType(FloatingActionButton));
      const width = 360.0;
      switch (h) {
        case Handedness.left:
          expect(fab.left, closeTo(Spacing.edgeSafe, 0.01));
        case Handedness.right:
          expect(fab.right, closeTo(width - Spacing.edgeSafe, 0.01));
        case Handedness.centerLeft:
          expect(fab.center.dx, inExclusiveRange(width / 4, width / 2));
        case Handedness.centerRight:
          expect(fab.center.dx, inExclusiveRange(width / 2, width * 3 / 4));
      }
      expect(find.text('Add thing'), findsNothing, reason: 'icon only');
      await tester.tap(find.byTooltip('Add thing'));
      expect(added, 1, reason: h.name);
    }
  });

  group('actions', () {
    testWidgets('a confirmed action runs once', (tester) async {
      var ran = 0;
      await pumpApp(
        tester,
        _page(
          sections: [
            EntitySection(
              rows: [
                _row(
                  'a',
                  actions: [
                    _action(
                      (_) async => ran++,
                      confirm: const EntityConfirm(
                        title: 'Delete it?',
                        confirmLabel: 'Yes delete',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      await tester.tap(find.text('Yes delete'));
      await tester.pumpAndSettle();
      expect(ran, 1);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => n++), child: Text('$n'));
}
