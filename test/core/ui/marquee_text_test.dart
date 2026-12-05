import 'package:coffee_diary/core/ui/marquee_text.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _long = 'Ethiopia Guji Hambela Natural Anaerobic Reserve 2026 lot 14';

Widget _host(
  Widget child, {
  double width = 200,
  bool reduce = false,
  double scale = 1,
  TextDirection dir = TextDirection.ltr,
}) => MaterialApp(
  theme: AppTheme.of(Brightness.light),
  home: Directionality(
    textDirection: dir,
    child: MediaQuery(
      data: MediaQueryData(
        disableAnimations: reduce,
        textScaler: TextScaler.linear(scale),
      ),
      child: Scaffold(
        body: Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  ),
);

Finder _moving() => find.descendant(
  of: find.byType(MarqueeText),
  matching: find.byType(Transform),
);

double _dx(WidgetTester tester) =>
    tester.widget<Transform>(_moving().first).transform.getTranslation().x;

void main() {
  testWidgets('fits: plain text, no ticker', (tester) async {
    await tester.pumpWidget(_host(const MarqueeText('Kenya')));
    expect(_moving(), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
    testWidgets('overflow ($dir): rests, scrolls to the end, rests, returns', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const MarqueeText(_long), dir: dir));
      final box = tester.getRect(find.byType(MarqueeText));
      final textFinder = find.descendant(
        of: find.byType(MarqueeText),
        matching: find.byType(Text),
      );
      final travel = tester.getSize(textFinder).width - box.width;
      final move = travel / MarqueeText.speed;
      expect(_dx(tester), 0);
      await tester.pump(const Duration(milliseconds: 1900));
      expect(_dx(tester), 0);
      await tester.pump(const Duration(seconds: 1)); // 0.9 s into the move
      expect(_dx(tester).abs(), greaterThan(20));
      // Past the move: the text's trailing edge meets the box's.
      await tester.pump(
        Duration(milliseconds: ((move - 0.9) * 1000).round() + 300),
      );
      final r = tester.getRect(textFinder);
      if (dir == TextDirection.ltr) {
        expect(r.right, closeTo(box.right, 0.5));
      } else {
        expect(r.left, closeTo(box.left, 0.5));
      }
      // Still resting there, then back at the start.
      await tester.pump(const Duration(seconds: 1));
      expect(_dx(tester).abs(), closeTo(travel, 0.5));
      await tester.pump(Duration(milliseconds: (move * 1000).round() + 1000));
      expect(_dx(tester).abs(), lessThan(1));
    });
  }

  testWidgets('a parent rebuild keeps the phase, a new text restarts it', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const MarqueeText(_long)));
    await tester.pump(const Duration(seconds: 3));
    final before = _dx(tester);
    expect(before, lessThan(0));
    await tester.pumpWidget(_host(const MarqueeText(_long)));
    expect(_dx(tester), before);
    await tester.pumpWidget(_host(const MarqueeText('$_long, again')));
    expect(_dx(tester), 0);
  });

  for (final off in ['animate false', 'disableAnimations']) {
    testWidgets('$off: ellipsis, nothing moves', (tester) async {
      await tester.pumpWidget(
        off == 'animate false'
            ? _host(const MarqueeText(_long, animate: false))
            : _host(const MarqueeText(_long), reduce: true),
      );
      expect(_moving(), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      final text = tester.widget<Text>(find.text(_long));
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.maxLines, 1);
    });
  }

  testWidgets('semantics read the full text once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(const MarqueeText(_long)));
    final labels = <String>[];
    void walk(SemanticsNode n) {
      if (n.label.contains('Ethiopia')) labels.add(n.label);
      n.visitChildren((c) {
        walk(c);
        return true;
      });
    }

    walk(tester.getSemantics(find.byType(MarqueeText)));
    expect(labels, [_long]);
    handle.dispose();
  });

  testWidgets('RTL moves rightwards', (tester) async {
    await tester.pumpWidget(
      _host(const MarqueeText(_long), dir: TextDirection.rtl),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(_dx(tester), greaterThan(0));
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('same height in every state (x$scale)', (tester) async {
      await tester.pumpWidget(_host(const MarqueeText('Kenya'), scale: scale));
      final fit = tester.getSize(find.byType(MarqueeText)).height;
      await tester.pumpWidget(_host(const MarqueeText(_long), scale: scale));
      expect(tester.getSize(find.byType(MarqueeText)).height, fit);
      await tester.pumpWidget(
        _host(const MarqueeText(_long, animate: false), scale: scale),
      );
      expect(tester.getSize(find.byType(MarqueeText)).height, fit);
    });
  }
}
