import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/safe_bottom.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _key = Key('action');

void main() {
  test('alignment and fabLocation per handedness', () {
    expect(Handedness.left.alignment, Alignment.centerLeft);
    expect(Handedness.center.alignment, Alignment.center);
    expect(Handedness.right.alignment, Alignment.centerRight);
    expect(Handedness.left.fabLocation, const HandedFabLocation(-1));
    expect(Handedness.center.fabLocation, const HandedFabLocation(0));
    expect(Handedness.right.fabLocation, const HandedFabLocation(1));
    expect(
      const HandedFabLocation(0).hashCode,
      const HandedFabLocation(0).hashCode,
    );
  });

  test('navSideInset: only center packs the bar, never below full width', () {
    double inset(Handedness h, double item) =>
        h.navSideInset(width: 360, count: 4, item: item);
    expect(inset(Handedness.center, 72), 36);
    expect(inset(Handedness.center, 100), 0);
    expect(inset(Handedness.left, 72), 0);
    expect(inset(Handedness.right, 72), 0);
  });

  for (final dir in const [TextDirection.ltr]) {
    group('$dir', () {
      for (final h in Handedness.values) {
        testWidgets('HandedActionArea child x for $h', (tester) async {
          await pumpApp(
            tester,
            const Scaffold(
              body: HandedActionArea(
                child: SizedBox(key: _key, width: 100, height: 40),
              ),
            ),
            handedness: h,
            textDirection: dir,
          );
          final width =
              tester.view.physicalSize.width / tester.view.devicePixelRatio;
          final rect = tester.getRect(find.byKey(_key));
          switch (h) {
            case Handedness.left:
              expect(rect.left, closeTo(Spacing.m, 0.01));
            case Handedness.center:
              expect(rect.center.dx, closeTo(width / 2, 0.01));
            case Handedness.right:
              expect(rect.right, closeTo(width - Spacing.m, 0.01));
          }
        });
      }
    });
  }

  for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('HandedActionArea is a framed bar in $mode, bare when nested', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const Scaffold(
          // Inside a SafeBottom (as in a sheet): no surface of its own.
          body: SafeBottom(
            child: HandedActionArea(child: SizedBox(height: 40)),
          ),
          bottomNavigationBar: HandedActionArea(
            child: SizedBox(key: _key, height: 40),
          ),
        ),
        settings: AppSettings(themeMode: mode),
      );
      final frame = find.byType(ActionBarFrame);
      expect(frame, findsOneWidget, reason: 'only the bottom bar is framed');
      final scheme = Theme.of(tester.element(frame)).colorScheme;
      final surface = tester.widget<Material>(
        find.descendant(of: frame, matching: find.byType(Material)).first,
      );
      expect(surface.color, scheme.surfaceContainer);
      expect(
        surface.color,
        isNot(Theme.of(tester.element(frame)).scaffoldBackgroundColor),
      );
      expect(
        surface.shape,
        Border(top: BorderSide(color: scheme.outlineVariant)),
      );
      // The border adds no height: padding + child + SafeBottom margin
      // (no system inset in the test view).
      expect(tester.getSize(frame).height, Spacing.m * 2 + 40 + Spacing.s);
    });
  }
}
