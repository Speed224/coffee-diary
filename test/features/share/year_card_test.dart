import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:coffee_diary/features/share/ui/year_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester,
  YearCardData data,
  Brightness brightness, {
  String locale = 'en',
}) async {
  tester.view.physicalSize = const Size(400, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(locale),
      home: Align(
        alignment: Alignment.topLeft,
        child: YearCard(data: data, brightness: brightness),
      ),
    ),
  );
}

void main() {
  const full = YearCardData(
    year: 2026,
    brews: 412,
    mass: '7,4 kg',
    topCoffee: 'Ethiopia Guji',
    coffees: 23,
    origins: 9,
    roasters: 6,
    average: '7,8',
    bestCoffee: 'Kenya AA',
    bestScore: '9,1',
    topMethod: 'V60',
    topMethodIcon: MethodIcon.mug,
    topMethodPercent: 42,
    countries: ['Kenya', 'Ethiopia', 'Brazil', 'Peru', 'Colombia'],
    spend: '186 €',
    perCup: '0,45 €',
    months: [10, 20, 30, 40, 35, 30, 20, 25, 30, 40, 50, 60],
  );

  for (final (brightness, locale) in [
    (Brightness.light, 'it'),
    (Brightness.dark, 'en'),
  ]) {
    testWidgets('full card, ${brightness.name}, $locale: fixed size, all '
        'values, spend', (tester) async {
      await _pump(tester, full, brightness, locale: locale);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(YearCard)), shareCardSize);
      expect(find.text('Kenya AA · 9,1'), findsOneWidget);
      expect(find.text('Ethiopia Guji'), findsOneWidget);
      expect(find.text('Kenya, Ethiopia, Brazil +2'), findsOneWidget);
      expect(
        find.text(
          locale == 'it'
              ? 'Spesa 186 € · 0,45 € a tazza'
              : 'Spent 186 € · 0,45 € a cup',
        ),
        findsOneWidget,
      );
      expect(find.text('412'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(locale == 'it' ? 'Card dell’anno' : 'Year card'),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('missing values and no prices are left out', (tester) async {
    await _pump(
      tester,
      const YearCardData(year: 2026, brews: 1, spend: '10 €'),
      Brightness.light,
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('a cup'), findsNothing); // spend needs perCup
    expect(find.text('1'), findsOneWidget);
    expect(find.text('brew'), findsOneWidget);
    expect(find.text('Average score'), findsNothing);
    expect(find.text('Best rated'), findsNothing);
    expect(find.text('Most brewed coffee'), findsNothing);
  });
}
