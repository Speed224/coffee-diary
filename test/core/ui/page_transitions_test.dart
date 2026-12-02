import 'package:coffee_diary/core/ui/page_transitions.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps an app on [AppTheme.light] and pushes a page; returns its route.
Future<PageRoute<void>> _push(WidgetTester tester) async {
  final nav = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: nav,
      theme: AppTheme.light(),
      home: const Scaffold(body: Text('Home')),
    ),
  );
  final route = MaterialPageRoute<void>(
    builder: (_) => const Scaffold(body: Text('Page')),
  );
  nav.currentState!.push(route);
  await tester.pumpAndSettle();
  return route;
}

void main() {
  test('both themes wrap the platform defaults with the app timing', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final builders = theme.pageTransitionsTheme.builders;
      final defaults = const PageTransitionsTheme().builders;
      expect(
        defaults[TargetPlatform.android],
        isA<PredictiveBackPageTransitionsBuilder>(),
      );
      final android = builders[TargetPlatform.android]!;
      final ios = builders[TargetPlatform.iOS]!;
      for (final (b, p) in [
        (android, TargetPlatform.android),
        (ios, TargetPlatform.iOS),
      ]) {
        expect(
          (b as TimedPageTransitionsBuilder).inner.runtimeType,
          defaults[p].runtimeType,
        );
      }
      for (final b in [android, ios]) {
        expect(b.transitionDuration, const Duration(milliseconds: 280));
        expect(b.reverseTransitionDuration, const Duration(milliseconds: 220));
      }
    }
  });

  testWidgets('a Material page route opens and closes with the app timing', (
    tester,
  ) async {
    final route = await _push(tester);
    expect(route.transitionDuration, PageMotion.push);
    expect(route.reverseTransitionDuration, PageMotion.pop);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('the iOS back swipe still pops', (tester) async {
    await _push(tester);
    expect(find.text('Page'), findsOneWidget);
    await tester.dragFrom(const Offset(5, 300), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Page'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
