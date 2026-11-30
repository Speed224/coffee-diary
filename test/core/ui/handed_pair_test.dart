import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _p = Key('primary');
const _s = Key('secondary');

Widget _pair({bool withSecondary = true}) => Scaffold(
  body: const SizedBox.expand(),
  bottomNavigationBar: HandedActionArea(
    child: HandedActionPair(
      primary: const SizedBox(key: _p, width: 120, height: 48),
      secondary: withSecondary
          ? Builder(
              builder: (context) => SizedBox(
                key: _s,
                width: 60,
                height: 48,
                child: Text(Directionality.of(context).name),
              ),
            )
          : null,
    ),
  ),
);

void main() {
  for (final dir in TextDirection.values) {
    group('$dir', () {
      for (final h in Handedness.values) {
        testWidgets('physical order and outer edge for $h', (tester) async {
          usePhoneView(tester);
          await pumpApp(tester, _pair(), handedness: h, textDirection: dir);
          final p = tester.getRect(find.byKey(_p));
          final s = tester.getRect(find.byKey(_s));
          expect(tester.takeException(), isNull);
          switch (h) {
            case Handedness.left:
              expect(p.left, closeTo(Spacing.m, 0.01));
              expect(s.left, closeTo(p.right + Spacing.m, 0.01));
            case Handedness.center:
              expect(s.right, closeTo(p.left - Spacing.m, 0.01));
              expect((s.left + p.right) / 2, closeTo(180, 0.01));
            case Handedness.right:
              expect(p.right, closeTo(360 - Spacing.m, 0.01));
              expect(s.right, closeTo(p.left - Spacing.m, 0.01));
          }
        });
      }

      testWidgets('children keep the surrounding text direction', (
        tester,
      ) async {
        await pumpApp(tester, _pair(), textDirection: dir);
        expect(find.text(dir.name), findsOneWidget);
      });
    });
  }

  testWidgets('without a secondary only the primary shows', (tester) async {
    await pumpApp(tester, _pair(withSecondary: false));
    expect(find.byKey(_p), findsOneWidget);
    expect(find.byKey(_s), findsNothing);
    expect(find.byType(Row), findsNothing);
  });
}
