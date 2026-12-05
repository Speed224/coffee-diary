import 'dart:async';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/utils/clock.dart';
import 'package:coffee_diary/features/stats/ui/charts/bar_chart.dart';
import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_filters.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';
import 'pump_app.dart';
import 'stats_fixture.dart';
import 'test_db.dart';

/// Opens the real app on the Stats tab at [statsNow] (360x640).
///
/// [seed] fills the database (default [statsFixture]; pass `(_) async {}`
/// for an empty one). [now] replaces [statsNow] as the clock. Returns the
/// database.
Future<AppDatabase> openStats(
  WidgetTester tester, {
  Future<void> Function(Fixtures fx)? seed,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1,
  List<Override> overrides = const [],
  AppDatabase? db,
  DateTime? now,
}) async {
  usePhoneView(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final database = db ?? createTestDb();
  await (seed ?? statsFixture)(Fixtures(database));
  await pumpCoffeeDiary(
    tester,
    db: database,
    settings: AppSettings(locale: locale, themeMode: themeMode),
    overrides: [
      nowProvider.overrideWithValue(() => now ?? statsNow),
      ...overrides,
    ],
  );
  await tapNavDestination(
    tester,
    locale.languageCode == 'it' ? 'Statistiche' : 'Stats',
  );
  return database;
}

/// The semantic labels of the bars of the consumption chart, in order.
///
/// Needs `tester.ensureSemantics()`.
List<String> barLabels(WidgetTester tester) {
  final out = <String>[];
  void walk(SemanticsNode n) {
    if (!n.label.contains('\n') &&
        n.label.contains(' · ') &&
        n.getSemanticsData().hasAction(SemanticsAction.tap)) {
      out.add(n.label);
    }
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(BarChart)));
  return out;
}

/// The center of bar [i] of the consumption chart, in global coordinates.
Offset barCenter(WidgetTester tester, int i) {
  final nodes = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (!n.label.contains('\n') &&
        n.label.contains(' · ') &&
        n.getSemanticsData().hasAction(SemanticsAction.tap)) {
      nodes.add(n);
    }
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(BarChart)));
  return tester.getTopLeft(find.byType(BarChart)) + nodes[i].rect.center;
}

/// Picks [option] in the filter field [field] of the open filters sheet: a
/// chip of the period row, or an option of a picker field.
Future<void> pickFilter(WidgetTester t, String field, String option) async {
  final sheet = find.byType(StatsFiltersSheet);
  final chip = find.descendant(
    of: sheet,
    matching: find.widgetWithText(ChoiceChip, option),
  );
  if (chip.evaluate().isNotEmpty) {
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pumpAndSettle();
    return;
  }
  await t.tap(find.descendant(of: sheet, matching: find.text(field)));
  await t.pumpAndSettle();
  await t.tap(find.text(option).last);
  await t.pumpAndSettle();
}

/// Opens the filters sheet from the floating button, picks [option] in
/// [field], closes it.
Future<void> applyFilter(WidgetTester t, String field, String option) async {
  await t.tap(find.byType(StatsFiltersButton));
  await t.pumpAndSettle();
  await pickFilter(t, field, option);
  await closeFilters(t);
}

/// Closes the filters sheet with the system back gesture: filters apply live
/// and the sheet has no OK button. (A tap outside misses at large text, where
/// the sheet reaches the top of the screen.)
Future<void> closeFilters(WidgetTester t) async {
  expect(find.text('OK'), findsNothing);
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(find.text('Clear filters'), findsNothing);
}

/// The vertical scroll offset of the Stats list.
double statsScroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(StatsScreen),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

/// Whether the chip labelled [label] is selected.
bool chipSelected(WidgetTester tester, String label) {
  final chip = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ChoiceChip),
  );
  return tester.widget<ChoiceChip>(chip.first).selected;
}

/// Scrolls the Stats list until [target] is on screen, in the middle of the
/// list (a widget at its very edge is under the bars at the bottom).
Future<void> scrollStatsTo(WidgetTester tester, Finder target) async {
  final list = find
      .descendant(
        of: find.byType(StatsScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(target, 200, scrollable: list);
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.4));
  await tester.pumpAndSettle();
}
