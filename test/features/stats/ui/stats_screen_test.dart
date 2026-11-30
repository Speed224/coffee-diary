import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/utils/clock.dart';
import 'package:coffee_diary/features/stats/ui/widgets/average_card.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_period_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/stats_fixture.dart';
import '../../../helpers/test_db.dart';

Future<void> _open(
  WidgetTester tester, {
  bool seed = true,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  usePhoneView(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final db = createTestDb();
  if (seed) await statsFixture(Fixtures(db));
  await pumpCoffeeDiary(
    tester,
    db: db,
    settings: AppSettings(locale: locale),
    overrides: [nowProvider.overrideWithValue(() => statsNow)],
  );
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(
        locale.languageCode == 'it' ? 'Statistiche' : 'Stats',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty state without brews, no period bar, no FAB', (t) async {
    await _open(t, seed: false);
    expect(find.text('No statistics yet'), findsOneWidget);
    expect(find.byType(StatsPeriodBar), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('shows tiles and cards, 4 destinations', (t) async {
    await _open(t);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Brews'), findsWidgets);
    expect(find.text('Coffee used'), findsOneWidget);
    expect(find.text('Consumption'), findsOneWidget);
    expect(find.byType(StatsPeriodBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('switching the period and the group keeps working', (t) async {
    await _open(t);
    await t.tap(find.text('12 weeks'));
    await t.pumpAndSettle();
    await t.tap(find.text('All'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Method'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Method'));
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AverageCard),
        matching: find.textContaining('rated'),
      ),
      findsWidgets,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Italian at text scale 1.3 has no overflow', (t) async {
    await _open(t, locale: const Locale('it'), textScale: 1.3);
    expect(find.text('Consumi'), findsOneWidget);
    expect(find.text('12 mesi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
