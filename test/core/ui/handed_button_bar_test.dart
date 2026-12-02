import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _p = Key('primary');
const _s = Key('secondary');

/// The bar in a card at 360 dp, with the long Italian scan labels.
Widget _bar() => const Scaffold(
  body: Padding(
    padding: EdgeInsets.all(Spacing.m),
    child: Card(
      child: Padding(
        padding: EdgeInsets.all(Spacing.m),
        child: HandedButtonBar(
          primary: FilledButton(
            key: _p,
            onPressed: null,
            child: Text('Aggiungi sacchetto'),
          ),
          secondary: TextButton(
            key: _s,
            onPressed: null,
            child: Text('È un caffè diverso'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  for (final h in Handedness.values) {
    testWidgets('IT at 360 dp wraps without overflow, primary at the $h '
        'edge below', (tester) async {
      usePhoneView(tester);
      await pumpApp(tester, _bar(), handedness: h, locale: const Locale('it'));
      expect(tester.takeException(), isNull);
      final p = tester.getRect(find.byKey(_p));
      final s = tester.getRect(find.byKey(_s));
      final card = tester.getRect(find.byType(HandedButtonBar));
      expect(card.right, lessThanOrEqualTo(360));
      expect(p.top, greaterThan(s.top), reason: 'stacked, primary last');
      switch (h) {
        case Handedness.left:
          expect(p.left, closeTo(card.left, 0.01));
        case Handedness.centerLeft || Handedness.centerRight:
          expect(p.center.dx, closeTo(card.center.dx, 0.01));
        case Handedness.right:
          expect(p.right, closeTo(card.right, 0.01));
      }
    });
  }

  testWidgets('short labels share a row, primary on the hand side', (
    tester,
  ) async {
    usePhoneView(tester);
    await pumpApp(
      tester,
      const Scaffold(
        body: HandedButtonBar(
          primary: SizedBox(key: _p, width: 80, height: 40),
          secondary: SizedBox(key: _s, width: 60, height: 40),
        ),
      ),
      handedness: Handedness.left,
    );
    final p = tester.getRect(find.byKey(_p));
    final s = tester.getRect(find.byKey(_s));
    expect(p.top, s.top);
    expect(p.left, 0);
    expect(s.left, p.right + Spacing.s);
  });

  testWidgets('a row that fits moves left < center-left < center-right < '
      'right at 360 dp, secondary on the inner side', (tester) async {
    usePhoneView(tester);
    final xs = <double>[];
    for (final h in Handedness.values) {
      await pumpApp(
        tester,
        const Scaffold(
          body: HandedButtonBar(
            primary: SizedBox(key: _p, width: 80, height: 40),
            secondary: SizedBox(key: _s, width: 60, height: 40),
          ),
        ),
        handedness: h,
      );
      final p = tester.getRect(find.byKey(_p));
      final s = tester.getRect(find.byKey(_s));
      expect(p.top, s.top, reason: '$h: one row');
      expect(s.left > p.left, h.leftSide, reason: '$h: secondary inner side');
      xs.add(p.center.dx);
    }
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThan(xs[i - 1]), reason: Handedness.values[i].name);
    }
    expect(xs[1], lessThan(180));
    expect(xs[2], greaterThan(180));
  });
}
