import 'package:coffee_diary/core/platform/launch_actions.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:flutter/services.dart';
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
  String? pending;

  /// The shortcut tapped while the app runs (warm start).
  Future<void> launch(String action) async {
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
}
