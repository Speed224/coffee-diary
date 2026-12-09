import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/stock/ui/widgets/remove_grams_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

final _t = DateTime.utc(2026, 3);

LotStock _bag(
  String id, {
  int weight = 250,
  double used = 0,
  DateTime? roast,
}) => LotStock(
  lot: Lot(
    id: id,
    coffeeId: 'c',
    weightGrams: weight,
    roastDate: roast,
    archived: false,
    createdAt: _t,
    updatedAt: _t,
  ),
  usedGrams: used,
);

/// Opens the sheet from a button; [result] gets what it returns.
Future<void> _open(
  WidgetTester tester,
  List<LotStock> bags, {
  Locale locale = const Locale('en'),
  Handedness handedness = Handedness.right,
  List<Object?>? result,
}) async {
  usePhoneView(tester);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final input = await showRemoveGramsSheet(
                context,
                bags: bags,
                initialLotId: bags.first.lot.id,
              );
              result?.add(input);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
    locale: locale,
    handedness: handedness,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder get _gramsField => find.byType(TextFormField).first;

void main() {
  testWidgets('refuses bad grams inline and returns the trimmed input', (
    tester,
  ) async {
    final result = <Object?>[];
    await _open(tester, [_bag('a')], result: result);
    for (final bad in ['', '0', '0.05', '1,5,5', '100000.1']) {
      await tester.enterText(_gramsField, bad);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(result, isEmpty, reason: bad);
      expect(find.text('Remove grams'), findsOneWidget, reason: bad);
    }
    await tester.enterText(_gramsField, '18,5');
    await tester.enterText(find.byType(TextFormField).last, '  Gave it away ');
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(result.single, (lotId: 'a', grams: 18.5, reason: 'Gave it away'));
  });

  testWidgets('a decimal left shows its decimal in EN and IT', (tester) async {
    await _open(tester, [_bag('a', weight: 250, used: 249.6)]);
    expect(find.text('0.4 of 250 g left'), findsOneWidget);
    await _open(tester, [
      _bag('a', weight: 250, used: 249.6),
    ], locale: const Locale('it'));
    expect(find.text('0,4 su 250 g rimasti'), findsOneWidget);
  });

  testWidgets('more than left warns but still removes; blank reason is null', (
    tester,
  ) async {
    final result = <Object?>[];
    await _open(tester, [_bag('a', weight: 100, used: 88)], result: result);
    expect(find.text('12 of 100 g left'), findsOneWidget);
    await tester.enterText(_gramsField, '18');
    await tester.pump();
    expect(
      find.text('More than the 12 g left: the bag will be overdrawn.'),
      findsOneWidget,
    );
    expect(find.text('Enter a valid number'), findsNothing);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(result.single, (lotId: 'a', grams: 18.0, reason: null));
  });

  testWidgets('chips only with several bags and the chosen bag is returned', (
    tester,
  ) async {
    await _open(tester, [_bag('a')]);
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.tapAt(const Offset(10, 10)); // dismiss
    await tester.pumpAndSettle();

    final result = <Object?>[];
    await _open(tester, [
      _bag('a', roast: DateTime.utc(2026, 2, 3)),
      _bag('b', used: 50),
    ], result: result);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(find.textContaining('Bag 2 ·'), findsOneWidget);
    await tester.tap(find.textContaining('Bag 2 ·'));
    await tester.pump();
    expect(find.text('200 of 250 g left'), findsWidgets);
    await tester.enterText(_gramsField, '5');
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(result.single, (lotId: 'b', grams: 5.0, reason: null));
  });

  testWidgets('dismissing returns null', (tester) async {
    final result = <Object?>[];
    await _open(tester, [_bag('a')], result: result);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(result, [null]);
  });

  testWidgets('the button sits at the hand side, edge-safe', (tester) async {
    for (final h in Handedness.values) {
      await _open(tester, [_bag('a')], handedness: h);
      final r = tester.getRect(find.widgetWithText(FilledButton, 'Remove'));
      switch (h) {
        case Handedness.left:
          expect(r.left, Spacing.edgeSafe);
        case Handedness.right:
          expect(r.right, 360 - Spacing.edgeSafe);
        case Handedness.centerLeft:
          expect(r.center.dx, lessThan(180));
          expect(r.left, greaterThan(Spacing.edgeSafe));
        case Handedness.centerRight:
          expect(r.center.dx, greaterThan(180));
      }
      expect(r.height, greaterThanOrEqualTo(48));
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final locale in [const Locale('en'), const Locale('it')]) {
    testWidgets(
      'no overflow, button above the keyboard (${locale.languageCode}, 2x)',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(tester, [
          _bag('a', roast: DateTime.utc(2026, 2, 3)),
          _bag('b'),
        ], locale: locale);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.enterText(_gramsField, '999');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final r = tester.getRect(find.byType(FilledButton));
        expect(r.bottom, lessThanOrEqualTo(640 - 300));
        expect(r.top, greaterThanOrEqualTo(0));
      },
    );
  }
}
