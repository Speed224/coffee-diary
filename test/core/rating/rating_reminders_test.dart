import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/rating_reminders.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late BrewsRepository repo;
  late FakeReminderScheduler scheduler;
  late RatingReminders reminders;
  late DateTime now;
  late bool foreground;
  final timers = FakeTimers();
  final prompts = <BrewEntry>[];
  final created = DateTime.utc(2026, 4, 1, 9);

  FakeTimer? active() => timers.active;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  final l10n = lookupAppLocalizations(const Locale('en'));

  setUp(() {
    db = createTestDb();
    fx = Fixtures(db);
    repo = BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
    );
    scheduler = FakeReminderScheduler();
    now = created.add(const Duration(minutes: 1));
    foreground = false;
    timers.clear();
    prompts.clear();
    reminders = RatingReminders(
      scheduler: scheduler,
      unratedSince: repo.watchUnratedSince,
      isForeground: () => foreground,
      minutes: 15,
      now: () => now,
      startTimer: timers.startTimer,
    );
    reminders.prompts.listen(prompts.add);
    addTearDown(reminders.dispose);
  });

  Future<String> newBrew() async {
    final coffee = await fx.coffee(name: 'Guji');
    final lot = await fx.lot(coffee);
    return fx.brew(lot, 15, createdAt: created);
  }

  test('schedules at createdAt + delay with localized texts', () async {
    final id = await newBrew();
    reminders
      ..setL10n(l10n)
      ..start();
    await settle();
    expect(scheduler.scheduled, hasLength(1));
    final s = scheduler.scheduled.single;
    expect(s.id, id);
    expect(s.at, created.add(const Duration(minutes: 15)));
    expect(s.title, l10n.reminderTitle);
    expect(s.body, startsWith('Guji · '));
    expect(s.channelName, l10n.reminderChannelName);
    expect(active()!.duration, const Duration(minutes: 14));
  });

  test('minutes 0 cancels, changing minutes reschedules', () async {
    final id = await newBrew();
    reminders
      ..setL10n(l10n)
      ..start();
    await settle();
    reminders.setMinutes(30);
    expect(
      scheduler.scheduled.last.at,
      created.add(const Duration(minutes: 30)),
    );
    reminders.setMinutes(0);
    expect(scheduler.cancelled, [id]);
    expect(active(), isNull);
  });

  test('a rating cancels the reminder', () async {
    final id = await newBrew();
    reminders
      ..setL10n(l10n)
      ..start();
    await settle();
    await RatingsRepository(db).save(id, const RatingDraft(overall: 8));
    await settle();
    expect(scheduler.cancelled, [id]);
  });

  test(
    'due in the foreground prompts and cancels; background does not',
    () async {
      final id = await newBrew();
      reminders
        ..setL10n(l10n)
        ..start();
      await settle();
      foreground = true;
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      expect(prompts.map((e) => e.brew.id), isEmpty);
      await settle();
      expect(prompts.map((e) => e.brew.id), [id]);
      expect(scheduler.cancelled, [id]);
    },
  );

  test('due in the background is left to the system notification', () async {
    await newBrew();
    reminders
      ..setL10n(l10n)
      ..start();
    await settle();
    now = created.add(const Duration(minutes: 15));
    timers.fireNext();
    await settle();
    expect(prompts, isEmpty);
    expect(scheduler.cancelled, isEmpty);
    // Resuming long after: past the grace, no prompt.
    foreground = true;
    now = created.add(const Duration(minutes: 40));
    reminders.onResume();
    await settle();
    expect(prompts, isEmpty);
  });

  test('markHandled cancels and is never scheduled again', () async {
    final id = await newBrew();
    reminders
      ..setL10n(l10n)
      ..start();
    await settle();
    reminders.markHandled(id);
    expect(scheduler.cancelled, [id]);
    reminders.setL10n(l10n);
    expect(scheduler.scheduled, hasLength(1));
  });

  Future<void> startWith({AppLocalizations? texts}) async {
    reminders
      ..setL10n(texts ?? l10n)
      ..start();
    await settle();
  }

  group('delay setting', () {
    test('Off cancels every pending reminder and the timer', () async {
      final a = await newBrew();
      final b = await fx.brew(
        null,
        10,
        createdAt: created.add(const Duration(minutes: 1)),
      );
      await startWith();
      reminders.setMinutes(0);
      expect(scheduler.cancelled.toSet(), {a, b});
      expect(timers.pending, isEmpty);
      // Off stays off: a resume or new emission schedules nothing.
      reminders.onResume();
      expect(scheduler.scheduled, hasLength(2));
    });
  });

  group('lifecycle of a brew', () {
    test('deleting an unrated brew cancels its reminder and timer', () async {
      final id = await newBrew();
      await startWith();
      await repo.delete(id);
      await settle();
      expect(scheduler.cancelled, [id]);
      expect(timers.pending, isEmpty);
    });
  });

  group('restart', () {
    test('a brew saved 5 minutes ago is scheduled', () async {
      final coffee = await fx.coffee(name: 'Guji');
      final lot = await fx.lot(coffee);
      now = created.add(const Duration(minutes: 5));
      final id = await fx.brew(lot, 15, createdAt: created);
      await startWith();
      expect(scheduler.scheduled.map((s) => s.id), [id]);
      expect(timers.active!.duration, const Duration(minutes: 10));
    });

    test('a brew saved 20 minutes ago is not', () async {
      final coffee = await fx.coffee(name: 'Guji');
      final lot = await fx.lot(coffee);
      now = created.add(const Duration(minutes: 20));
      await fx.brew(lot, 15, createdAt: created);
      await startWith();
      expect(scheduler.scheduled, isEmpty);
      expect(prompts, isEmpty);
    });
  });

  group('settled reminders', () {
    Future<String> start15() async {
      final id = await newBrew();
      reminders
        ..setL10n(l10n)
        ..start();
      await settle();
      return id;
    }

    test(
      'raising the delay after a background delivery never reschedules',
      () async {
        final id = await start15();
        expect(scheduler.scheduled, hasLength(1));
        now = created.add(const Duration(minutes: 15));
        timers.fireNext();
        await settle();
        reminders.setMinutes(30);
        reminders.onResume();
        await settle();
        expect(scheduler.scheduled, hasLength(1), reason: 'only the first one');
        expect(scheduler.cancelled, isNot(contains(id)));
        expect(timers.pending, isEmpty);
      },
    );
  });

  group('scheduler failures', () {
    test('a throwing scheduler never breaks the service', () async {
      final failing = _FailingScheduler();
      final r = RatingReminders(
        scheduler: failing,
        unratedSince: repo.watchUnratedSince,
        isForeground: () => true,
        minutes: 15,
        now: () => now,
        startTimer: timers.startTimer,
      );
      addTearDown(r.dispose);
      final prompted = <BrewEntry>[];
      r.prompts.listen(prompted.add);
      final id = await newBrew();
      r
        ..setL10n(l10n)
        ..start();
      await settle();
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      await settle();
      expect(failing.calls, greaterThan(0));
      expect(prompted.map((e) => e.brew.id), [id]);
      await RatingsRepository(db).save(id, const RatingDraft(overall: 5));
      await settle();
      r.markHandled(id);
      await r.cancelAll();
    });
  });
}

class _FailingScheduler extends FakeReminderScheduler {
  _FailingScheduler() : error = null;

  final Object? error;
  int calls = 0;

  @override
  Future<void> schedule({
    required String id,
    required DateTime at,
    required String title,
    required String body,
    required String channelName,
  }) async {
    calls++;
    throw error ?? PlatformException(code: 'x');
  }

  @override
  Future<void> cancel(String id) async {
    calls++;
    throw error ?? PlatformException(code: 'x');
  }
}
