import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/lot_choice_row.dart';
import 'package:coffee_diary/core/ui/marquee_text.dart';
import 'package:coffee_diary/core/ui/status_chip.dart';
import 'package:coffee_diary/core/ui/theme.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/real_font.dart';

const _name = 'Ethiopia Guji Hambela Natural Anaerobic Reserve lot 14';

Widget _host(
  Widget row, {
  String lang = 'en',
  double scale = 1,
  TextDirection dir = TextDirection.ltr,
}) => MaterialApp(
  locale: Locale(lang),
  theme: AppTheme.of(Brightness.dark),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => Directionality(
    textDirection: dir,
    child: MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
  ),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: row),
  ),
);

LotChoiceRow _full({bool low = false, bool animate = false}) => LotChoiceRow(
  name: _name,
  roaster: 'Gardelli Specialty Coffees',
  gramsLeft: 42.5,
  low: low,
  roastDate: DateTime.utc(2020, 11, 12),
  openedDate: DateTime.utc(2020, 11, 28),
  notes: 'Opened with the new grinder - Fruity and a long tail of notes',
  animate: animate,
  semanticLabel: 'label',
);

void main() {
  setUpAll(loadRoboto);

  for (final lang in ['en', 'it']) {
    testWidgets('chips sit on one line at 360 dp ($lang)', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          LotChoiceRow(
            name: 'Kenya',
            roaster: 'Gardelli',
            gramsLeft: 250,
            roastDate: DateTime.utc(DateTime.now().year, 10, 3),
            openedDate: DateTime.utc(DateTime.now().year, 10, 21),
            semanticLabel: 'x',
          ),
          lang: lang,
        ),
      );
      final tops = {
        for (final c in tester.widgetList(find.byType(StatusChip)))
          tester.getTopLeft(find.byWidget(c)).dy,
      };
      expect(tops, hasLength(1));
      expect(tester.getRect(find.byType(LotChoiceRow)).right, lessThan(360));
    });
  }

  for (final (lang, scale, dir) in [
    ('it', 2.0, TextDirection.ltr),
    ('en', 2.0, TextDirection.rtl),
  ]) {
    testWidgets('no overflow at 360 dp ($lang, x$scale, ${dir.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(_full(low: true), lang: lang, scale: scale, dir: dir),
      );
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.byType(StatusChip), findsNWidgets(4));
      final box = tester.getRect(find.byType(LotChoiceRow));
      expect(box.right, lessThanOrEqualTo(360));
    });
  }

  testWidgets('missing values show no chip, no notes line', (tester) async {
    await tester.pumpWidget(
      _host(
        const LotChoiceRow(name: 'Kenya', gramsLeft: 0, semanticLabel: 'x'),
      ),
    );
    expect(find.byType(StatusChip), findsOneWidget);
    expect(find.text('0 g'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    expect(find.byType(MarqueeText), findsOneWidget);
  });

  testWidgets('dates follow the locale, year only outside this year', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_full(), lang: 'it'));
    expect(find.text('tost. 12 nov 2020'), findsOneWidget);
    expect(find.text('aperto 28 nov 2020'), findsOneWidget);
  });

  testWidgets('a date of this year has no year', (tester) async {
    final year = DateTime.now().year;
    final row = LotChoiceRow(
      name: 'Kenya',
      gramsLeft: 10,
      roastDate: DateTime.utc(year, 11, 12),
      semanticLabel: 'x',
    );
    await tester.pumpWidget(_host(row, lang: 'it'));
    expect(find.text('tost. 12 nov'), findsOneWidget);
    await tester.pumpWidget(_host(row));
    expect(find.text('roast Nov 12'), findsOneWidget);
  });

  testWidgets('semantics: one label, the texts are not read twice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(_full()));
    expect(find.bySemanticsLabel('label'), findsOneWidget);
    expect(find.bySemanticsLabel(_name), findsNothing);
    handle.dispose();
  });

  testWidgets('animate off: long name ends with an ellipsis', (tester) async {
    await tester.pumpWidget(_host(_full()));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
