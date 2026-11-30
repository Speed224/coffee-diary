import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Shared finders and actions for the rating flow and phone tests.

/// The [ScoreBar] named [label] (its semantic label).
Finder scoreBar(String label, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (w) => w is ScoreBar && w.semanticLabel == label,
      skipOffstage: skipOffstage,
    );

/// Taps segment [n] (1-10) of the bar [label], scrolling it into view first.
Future<void> tapScore(WidgetTester tester, String label, int n) async {
  final bar = scoreBar(label);
  await tester.ensureVisible(bar);
  await tester.pump();
  final r = tester.getRect(bar);
  await tester.tapAt(
    Offset(r.left + r.width * (n - 0.5) / maxScore, r.center.dy),
  );
  await tester.pump();
}

/// How many segments of the bar [label] are filled, read from the colors.
int filledSegments(WidgetTester tester, String label) {
  final bar = scoreBar(label);
  final scheme = Theme.of(tester.element(bar)).colorScheme;
  var n = 0;
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(of: bar, matching: find.byType(DecoratedBox)),
  )) {
    final d = box.decoration;
    if (d is BoxDecoration && d.color == scheme.secondary) n++;
  }
  return n;
}
