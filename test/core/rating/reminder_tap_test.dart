import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/platform/reminder_scheduler.dart';
import 'package:coffee_diary/core/rating/rating_providers.dart';
import 'package:coffee_diary/core/rating/rating_reminders.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/rating/ui/rating_reminder_host.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Hosts [RatingReminderHost] on a tiny router: '/' and the rating route.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;
  final scheduler = FakeReminderScheduler();
  final timers = FakeTimers();
  final created = DateTime.utc(2026, 4, 1, 9);
  late DateTime now = created.add(const Duration(minutes: 1));
  bool foreground = true;
  late final AppDatabase db = createTestDb();
  late final Fixtures fx = Fixtures(db);
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('home')),
        routes: [
          GoRoute(
            path: 'brews/:id/rate',
            builder: (_, state) =>
                Scaffold(body: Text('rate ${state.pathParameters['id']}')),
          ),
        ],
      ),
    ],
  );

  Future<String> brew() async {
    final coffee = await fx.coffee(name: 'Guji');
    final lot = await fx.lot(coffee);
    return fx.brew(lot, 15, createdAt: created);
  }

  Future<void> pump({AppSettings settings = const AppSettings()}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(db, settings),
          reminderSchedulerProvider.overrideWithValue(scheduler),
          routerProvider.overrideWithValue(router),
          ratingRemindersProvider.overrideWith((ref) {
            final r = RatingReminders(
              scheduler: scheduler,
              unratedSince: BrewsRepository(
                db,
                DepletionService(
                  LotsRepository(db),
                  db,
                  autoArchive: () => false,
                ),
              ).watchUnratedSince,
              isForeground: () => foreground,
              minutes: 15,
              now: () => now,
              startTimer: timers.startTimer,
            );
            ref.onDispose(r.dispose);
            return r;
          }),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp.router(
            routerConfig: ref.watch(routerProvider),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: ref.watch(settingsProvider).locale,
            builder: (context, child) => RatingReminderHost(child: child!),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
}

void main() {
  group('FakeReminderScheduler tap', () {
    test('takeTap returns the id once, then null', () async {
      final s = FakeReminderScheduler()..simulateTap('b1');
      expect(await s.takeTap(), 'b1');
      expect(await s.takeTap(), isNull);
    });

    test('warm: tapped emits before takeTap is read', () async {
      final s = FakeReminderScheduler();
      final emitted = expectLater(s.tapped, emits(anything));
      s.simulateTap('b2');
      await emitted;
      expect(await s.takeTap(), 'b2');
    });
  });

  group('RatingReminderHost', () {
    testWidgets('cold start: a pending tap opens the rating screen', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.scheduler.simulateTap('brew-1');
      await rig.pump();
      expect(rig.location, '/brews/brew-1/rate');
      expect(find.text('rate brew-1'), findsOneWidget);
      // Back returns to the page below (Diary on a real cold start).
      rig.router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(await rig.scheduler.takeTap(), isNull);
    });

    testWidgets('warm: a tap while running opens the rating screen', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      expect(rig.location, '/');
      rig.scheduler.simulateTap('brew-2');
      await tester.pumpAndSettle();
      expect(rig.location, '/brews/brew-2/rate');
    });

    testWidgets('no tap, no navigation', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      expect(rig.location, '/');
    });

    testWidgets('resuming with a pending tap opens the rating screen', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      // Native stored the tap but the Dart stream missed it.
      rig.scheduler.simulateTap('brew-3');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(rig.location, '/brews/brew-3/rate');
    });

    testWidgets('foreground at due shows a SnackBar and no notification', (
      tester,
    ) async {
      final rig = _Rig(tester);
      final id = await rig.brew();
      await rig.pump();
      expect(rig.scheduler.scheduled.map((s) => s.id), [id]);
      rig.now = rig.created.add(const Duration(minutes: 15));
      rig.timers.fireNext();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('How was Guji?'), findsOneWidget);
      expect(rig.scheduler.cancelled, [id]);
      await tester.tap(find.text('Rate'));
      await tester.pumpAndSettle();
      expect(rig.location, '/brews/$id/rate');
    });

    testWidgets('background at due: no SnackBar, the notification stays', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.brew();
      rig.foreground = false;
      await rig.pump();
      rig.now = rig.created.add(const Duration(minutes: 15));
      rig.timers.fireNext();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(rig.scheduler.scheduled, hasLength(1));
      expect(rig.scheduler.cancelled, isEmpty);
    });

    testWidgets('the prompt is Italian under the Italian locale', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.brew();
      await rig.pump(settings: const AppSettings(locale: Locale('it')));
      expect(rig.scheduler.scheduled.single.title, 'Com’era il caffè?');
      rig.now = rig.created.add(const Duration(minutes: 15));
      rig.timers.fireNext();
      await tester.pumpAndSettle();
      expect(find.text('Com’era Guji?'), findsOneWidget);
      expect(find.text('Valuta'), findsOneWidget);
    });

    testWidgets('texts are set before anything is scheduled', (tester) async {
      final rig = _Rig(tester);
      await rig.brew();
      await rig.pump();
      // Every scheduled reminder already carries the localized title.
      expect(rig.scheduler.scheduled, isNotEmpty);
      expect(
        rig.scheduler.scheduled.every((s) => s.title == 'How was the coffee?'),
        isTrue,
      );
    });
  });
}
