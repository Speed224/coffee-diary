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

  group('inner', () {
    const inner = Key('inner');
    Widget withInner({bool secondary = true}) => Scaffold(
      body: const SizedBox.expand(),
      bottomNavigationBar: HandedActionArea(
        child: HandedActionPair(
          primary: const SizedBox(key: _p, width: 120, height: 48),
          secondary: secondary
              ? const SizedBox(key: _s, width: 60, height: 48)
              : null,
          inner: const SizedBox(key: inner, width: 50, height: 48),
        ),
      ),
    );

    for (final dir in TextDirection.values) {
      for (final h in Handedness.values) {
        testWidgets('$dir $h: inner is beyond the secondary', (tester) async {
          usePhoneView(tester);
          await pumpApp(tester, withInner(), handedness: h, textDirection: dir);
          expect(tester.takeException(), isNull);
          final p = tester.getRect(find.byKey(_p));
          final s = tester.getRect(find.byKey(_s));
          final i = tester.getRect(find.byKey(inner));
          if (h == Handedness.left) {
            expect(s.left, closeTo(p.right + Spacing.m, 0.01));
            expect(i.left, closeTo(s.right + Spacing.m, 0.01));
          } else {
            expect(s.right, closeTo(p.left - Spacing.m, 0.01));
            expect(i.right, closeTo(s.left - Spacing.m, 0.01));
          }
          expect(i.width, 50, reason: 'natural size');
        });
      }
    }

    testWidgets('inner alone sits on the inner side of the primary', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(tester, withInner(secondary: false));
      final p = tester.getRect(find.byKey(_p));
      final i = tester.getRect(find.byKey(inner));
      expect(i.right, closeTo(p.left - Spacing.m, 0.01));
    });

    testWidgets('short space: secondary keeps its size, primary shrinks', (
      tester,
    ) async {
      useTallView(tester, size: const Size(200, 400));
      await pumpApp(
        tester,
        const Scaffold(
          bottomNavigationBar: HandedActionArea(
            child: HandedActionPair(
              primary: SizedBox(key: _p, width: 400, height: 48),
              secondary: SizedBox(key: _s, width: 48, height: 48),
              inner: SizedBox(key: inner, width: 40, height: 48),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final p = tester.getRect(find.byKey(_p)).width;
      final s = tester.getRect(find.byKey(_s)).width;
      expect(tester.getRect(find.byKey(inner)).width, lessThan(40));
      expect(s, 48);
      // 200 - 2*m padding - secondary - inner - 2 gaps.
      final i = tester.getRect(find.byKey(inner)).width;
      expect(p + i, closeTo(200 - 2 * Spacing.m - 48 - 2 * Spacing.m, 0.01));
    });
  });
}
