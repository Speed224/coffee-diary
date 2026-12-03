import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/ui/guide_cards.dart';
import 'package:coffee_diary/core/ui/recipe_step_icon.dart';
import 'package:coffee_diary/core/ui/step_row.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

void main() {
  testWidgets('StepRow: tap opens, Delete removes, error shows', (
    tester,
  ) async {
    var taps = 0;
    var deletes = 0;
    await pumpKit(
      tester,
      Material(
        child: StepRow(
          icon: RecipeStepKind.pour.icon,
          time: '0:45–1:05',
          label: 'Pour 1',
          grams: '105 g',
          error: 'Overlaps the step before',
          semanticsLabel: 'Pour 1, 0:45 to 1:05, 105 grams',
          onTap: () => taps++,
          onDelete: () => deletes++,
        ),
      ),
    );
    expect(find.text('Overlaps the step before'), findsOneWidget);
    expect(find.bySemanticsLabel('Pour 1, 0:45 to 1:05, 105 grams'), findsOne);
    await tester.tap(find.text('Pour 1'));
    await tester.tap(find.byTooltip('Delete'));
    expect((taps, deletes), (1, 1));
  });

  testWidgets('GuideStepCard: the now card shows every line, one live node', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpKit(
      tester,
      const Material(
        child: Column(
          children: [
            GuideStepCard(level: GuideLevel.past, main: 'Blooming · 45 g'),
            GuideStepCard(
              title: 'Now · pour 1 of 2',
              main: 'Pour 105 g',
              until: 'until 1:05',
              progress: 0.35,
              estimate: '≈ 37 g poured',
              total: 'total ≈ 82 / 250 g',
            ),
            GuideStepCard(
              level: GuideLevel.near,
              main: 'Pour 2 · 100 g',
              detail: 'Wait until 1:15',
            ),
            GuideStepCard(level: GuideLevel.far, main: 'Swirl'),
          ],
        ),
      ),
    );
    for (final s in [
      'Blooming · 45 g',
      'Now · pour 1 of 2',
      'Pour 105 g',
      'until 1:05',
      '≈ 37 g poured',
      'total ≈ 82 / 250 g',
      'Pour 2 · 100 g',
      'Wait until 1:15',
      'Swirl',
    ]) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Narrower and smaller away from the current step; only now is live.
    double width(String t) => tester
        .getSize(
          find
              .ancestor(
                of: find.text(t),
                matching: find.byType(FractionallySizedBox),
              )
              .first,
        )
        .width;
    expect(width('Pour 2 · 100 g'), greaterThan(width('Swirl')));
    // Exactly one live region: the now card.
    final live = <String>[];
    void walk(SemanticsNode n) {
      if (n.flagsCollection.isLiveRegion) live.add(n.label);
      n.visitChildren((SemanticsNode c) {
        walk(c);
        return true;
      });
    }

    walk(tester.getSemantics(find.byType(Scaffold)));
    expect(live.length, 1);
    expect(live.single, contains('Now · pour 1 of 2'));
    semantics.dispose();
  });

  testWidgets('every step kind has an icon and an English name', (
    tester,
  ) async {
    late BuildContext context;
    await pumpKit(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    );
    final labels = {for (final k in RecipeStepKind.values) k.label(context)};
    expect(labels.length, RecipeStepKind.values.length);
    expect(labels, isNot(contains('')));
    expect(RecipeStepKind.drawdownEnd.label(context), 'Drawdown ends');
  });
}
