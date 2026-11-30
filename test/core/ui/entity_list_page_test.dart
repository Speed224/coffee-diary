import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/entity_list_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

const _loadError = 'Couldn’t load this. Try again.';
const _saveError = 'Couldn’t save. Try again.';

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
    testWidgets('null sections show a spinner', (tester) async {
      // pumpApp settles, which never happens with a spinner: pump manually.
      await tester.pumpWidget(
        testApp(
          _page(sections: null),
          settings: const AppSettings(),
          db: createTestDb(),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('failed shows the load error', (tester) async {
      await pumpApp(tester, _page(failed: true, sections: null));
      expect(find.text(_loadError), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('no rows (also only empty sections) shows the empty state', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _page(
          sections: const [EntitySection(title: 'Empty', rows: [])],
        ),
      );
      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.text('Add one'), findsOneWidget);
      expect(find.text('Empty'), findsNothing);
    });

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

    testWidgets('no add button without onAdd', (tester) async {
      await pumpApp(tester, _page());
      expect(find.byType(FloatingActionButton), findsNothing);
    });
  });

  group('add button follows handedness', () {
    for (final h in Handedness.values) {
      testWidgets(h.name, (tester) async {
        usePhoneView(tester);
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
            expect(fab.left, closeTo(16, 0.01));
          case Handedness.right:
            expect(fab.right, closeTo(width - 16, 0.01));
          case Handedness.center:
            expect(fab.center.dx, closeTo(width / 2, 0.01));
        }
        await tester.tap(find.text('Add thing'));
        expect(added, 1);
      });
    }
  });

  group('actions', () {
    testWidgets('a cancelled confirm does not run the action', (tester) async {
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
                        message: 'Really',
                        confirmLabel: 'Yes delete',
                        destructive: true,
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
      expect(find.text('Delete it?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ran, 0);
    });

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

    testWidgets('an action without confirm runs immediately', (tester) async {
      var ran = 0;
      await pumpApp(
        tester,
        _page(
          sections: [
            EntitySection(
              rows: [
                _row('a', actions: [_action((_) async => ran++)]),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      expect(ran, 1);
    });

    testWidgets('InUseException shows inUseMessage in a visible SnackBar', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _page(
          inUseMessage: 'Still in use',
          sections: [
            EntitySection(
              rows: [
                _row(
                  'a',
                  actions: [_action((_) async => throw const InUseException())],
                ),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      expect(find.text('Still in use').hitTestable(), findsOneWidget);
      expect(find.text(_saveError), findsNothing);
    });

    testWidgets('InUseException without a message falls back to save error', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _page(
          sections: [
            EntitySection(
              rows: [
                _row(
                  'a',
                  actions: [_action((_) async => throw const InUseException())],
                ),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      expect(find.text(_saveError), findsOneWidget);
    });

    testWidgets('NotFoundException shows the save error, no crash', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _page(
          inUseMessage: 'Still in use',
          sections: [
            EntitySection(
              rows: [
                _row(
                  'a',
                  actions: [
                    _action((_) async => throw const NotFoundException()),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      expect(tester.takeException(), isNull);
      expect(find.text(_saveError).hitTestable(), findsOneWidget);
      expect(find.text('Still in use'), findsNothing);
    });

    testWidgets('another Exception shows the save error', (tester) async {
      await pumpApp(
        tester,
        _page(
          inUseMessage: 'Still in use',
          sections: [
            EntitySection(
              rows: [
                _row(
                  'a',
                  actions: [_action((_) async => throw Exception('boom'))],
                ),
              ],
            ),
          ],
        ),
      );
      await _runAction(tester, 'a');
      expect(find.text(_saveError).hitTestable(), findsOneWidget);
      expect(find.text('Still in use'), findsNothing);
    });
  });

  testWidgets('phone size: the last row menu is tappable above the FAB', (
    tester,
  ) async {
    usePhoneView(tester);
    var ran = 0;
    await pumpApp(
      tester,
      _page(
        onAdd: () {},
        sections: [
          EntitySection(
            rows: [
              for (var i = 0; i < 14; i++)
                _row('r$i', actions: [_action((_) async => ran++)]),
            ],
          ),
        ],
      ),
      handedness: Handedness.right,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final menu = find.descendant(
      of: find.byKey(const ValueKey('r13')),
      matching: find.byType(PopupMenuButton<EntityAction>),
    );
    expect(menu.hitTestable(), findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(ran, 1);
  });
}
