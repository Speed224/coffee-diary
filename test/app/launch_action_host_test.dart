import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/app/routes.dart';
import 'package:coffee_diary/core/platform/launch_actions.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

// The "New brew" home-screen shortcut (ADR-0045), Dart side, over a fake
// `coffee_diary/launch` channel. The native sides (Android shortcuts.xml +
// MainActivity, iOS quick action + scene delegate) need a device.

/// A fake native side: holds one action until Dart takes it.
class _FakeNative {
  _FakeNative(this.tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ChannelLaunchActions.defaultChannel,
      (call) async {
        if (call.method != 'take') return null;
        final action = pending;
        pending = null;
        return action;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ChannelLaunchActions.defaultChannel,
        null,
      ),
    );
  }

  final WidgetTester tester;
  Object? pending;

  /// The shortcut tapped while the app runs (warm start).
  Future<void> launch(Object action) async {
    pending = action;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      ChannelLaunchActions.defaultChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('launched'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('cold start opens the brew form', (tester) async {
    _FakeNative(tester).pending = 'newBrew';
    await pumpCoffeeDiary(tester);
    expect(find.byType(BrewFormScreen), findsOneWidget);
  });

  testWidgets('warm start opens it once; unknown actions do nothing', (
    tester,
  ) async {
    final native = _FakeNative(tester);
    await pumpCoffeeDiary(tester);
    expect(find.byType(BrewFormScreen), findsNothing);

    await native.launch('somethingElse');
    expect(find.byType(BrewFormScreen), findsNothing);

    await native.launch('newBrew');
    expect(find.byType(BrewFormScreen), findsOneWidget);
    // A second tap while the form is open does not stack another one.
    await native.launch('newBrew');
    expect(find.byType(BrewFormScreen, skipOffstage: false), findsOneWidget);
  });

  group('coffee link (ADR-0050)', () {
    const link = 'https://speed224.dev/coffee-diary/c/#1~Name';

    testWidgets('cold start pushes the import route with the link', (
      tester,
    ) async {
      _FakeNative(tester).pending = {'action': 'openLink', 'link': link};
      await pumpCoffeeDiary(tester);
      final router = ProviderScope.containerOf(
        tester.element(find.byType(CoffeeDiaryApp)),
      ).read(routerProvider);
      expect(router.state.uri.path, AppRoutes.coffeeImport);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppRoutes.coffeeImport,
      );
    });

    testWidgets('warm start keeps an open form underneath; a second link '
        'replaces the preview', (tester) async {
      final native = _FakeNative(tester);
      await pumpCoffeeDiary(tester);
      await native.launch('newBrew');
      expect(find.byType(BrewFormScreen), findsOneWidget);

      await native.launch({'action': 'openLink', 'link': link});
      final router = ProviderScope.containerOf(
        tester.element(find.byType(CoffeeDiaryApp)),
      ).read(routerProvider);
      expect(router.state.uri.path, AppRoutes.coffeeImport);
      expect(find.byType(BrewFormScreen, skipOffstage: false), findsOneWidget);
      final depth = router.routerDelegate.currentConfiguration.matches.length;

      await native.launch({'action': 'openLink', 'link': '$link-2'});
      expect(router.routerDelegate.currentConfiguration.matches.length, depth);
      expect(find.byType(BrewFormScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('openLink without a link does nothing', (tester) async {
      final native = _FakeNative(tester);
      await pumpCoffeeDiary(tester);
      await native.launch({'action': 'openLink'});
      await native.launch('openLink');
      final router = ProviderScope.containerOf(
        tester.element(find.byType(CoffeeDiaryApp)),
      ).read(routerProvider);
      expect(router.state.uri.path, isNot(AppRoutes.coffeeImport));
    });

    test('parseLaunchRequest accepts both shapes', () {
      expect(parseLaunchRequest('newBrew'), (
        action: LaunchAction.newBrew,
        link: null,
      ));
      expect(parseLaunchRequest({'action': 'newBrew', 'link': null}), (
        action: LaunchAction.newBrew,
        link: null,
      ));
      expect(parseLaunchRequest({'action': 'openLink', 'link': link}), (
        action: LaunchAction.openLink,
        link: link,
      ));
      expect(parseLaunchRequest({'action': 'openLink', 'link': ''}), isNull);
      expect(parseLaunchRequest({'action': 'nope'}), isNull);
      expect(parseLaunchRequest(42), isNull);
      expect(parseLaunchRequest(null), isNull);
    });
  });
}
