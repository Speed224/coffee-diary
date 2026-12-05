import 'package:coffee_diary/core/platform/speech.dart';
import 'package:coffee_diary/features/brew/ui/timer/guide_voice_toggle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_speech.dart';
import '../../../helpers/pump_app.dart';

// The voice coach switch without a voice (BT14, BT18, review R19 M3).

/// Runs [body] as [platform] (the Settings action is Android only).
Future<void> _as(TargetPlatform platform, Future<void> Function() body) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Widget _button(FakeSpeech speech) => ProviderScope(
  overrides: [speechProvider.overrideWithValue(speech)],
  child: Scaffold(appBar: AppBar(actions: const [GuideVoiceButton()])),
);

void main() {
  for (final status in [SpeechStatus.noVoice, SpeechStatus.unavailable]) {
    testWidgets('the speaker stays off on $status and says why', (
      tester,
    ) async {
      final speech = FakeSpeech(status);
      await pumpApp(tester, _button(speech));
      expect(find.byIcon(Icons.volume_off), findsOneWidget);

      await tester.tap(find.byType(IconButton));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byIcon(Icons.volume_off), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.textContaining(
          status == SpeechStatus.noVoice
              ? 'No offline English voice'
              : 'not available',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('the Settings switch stays off, says why, frees the engine', (
    tester,
  ) async {
    usePhoneView(tester);
    final speech = FakeSpeech(SpeechStatus.noVoice);
    await pumpCoffeeDiary(
      tester,
      overrides: [speechProvider.overrideWithValue(speech)],
    );
    await tapNavDestination(tester, 'Settings');
    final tile = find.widgetWithText(SwitchListTile, 'Voice coach');
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 120));
    await tester.pump();
    await tester.tap(tile);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(speech.prepares, ['en']);
    expect(speech.releases, 1);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    final android = platform == TargetPlatform.android;
    testWidgets('the Settings action ${android ? 'shows' : 'is absent'} '
        'on $platform', (tester) async {
      await _as(platform, () async {
        final speech = FakeSpeech(SpeechStatus.noVoice);
        await pumpApp(tester, _button(speech));
        await tester.tap(find.byType(IconButton));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 400));
        final action = find.widgetWithText(SnackBarAction, 'Settings');
        expect(action, android ? findsOneWidget : findsNothing);
        if (android) {
          await tester.tap(action);
          await tester.pump();
          expect(speech.settingsOpened, 1);
        }
      });
    });
  }
}
