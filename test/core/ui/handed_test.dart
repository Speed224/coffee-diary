import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _key = Key('action');
const _fabKey = Key('fab');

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

  for (final dir in TextDirection.values) {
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

        testWidgets('FAB x for $h', (tester) async {
          await pumpApp(
            tester,
            Consumer(
              builder: (context, ref, _) => Scaffold(
                floatingActionButtonLocation: ref
                    .watch(handednessProvider)
                    .fabLocation,
                floatingActionButton: const FloatingActionButton(
                  key: _fabKey,
                  onPressed: null,
                  child: Icon(Icons.add),
                ),
              ),
            ),
            handedness: h,
            textDirection: dir,
          );
          final width =
              tester.view.physicalSize.width / tester.view.devicePixelRatio;
          final rect = tester.getRect(find.byKey(_fabKey));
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
}
