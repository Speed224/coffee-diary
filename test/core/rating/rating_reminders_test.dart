import 'dart:async';

import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/rating_reminders.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:drift/drift.dart' show Value;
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

  test('nothing is scheduled before the texts are known', () async {
    await newBrew();
    reminders.start();
    await settle();
    expect(scheduler.scheduled, isEmpty);
    reminders.setL10n(l10n);
    expect(scheduler.scheduled, hasLength(1));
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

  group('texts', () {
    test(
      'body is "coffee · method", or the method alone without a bag',
      () async {
        final coffee = await fx.coffee(name: 'Guji');
        final lot = await fx.lot(coffee);
        final withBag = await fx.brew(lot, 15, createdAt: created);
        final noBag = await fx.brew(
          null,
          15,
          createdAt: created.add(const Duration(seconds: 1)),
        );
        await startWith();
        final byId = {for (final s in scheduler.scheduled) s.id: s};
        expect(byId[withBag]!.body, startsWith('Guji · '));
        expect(byId[noBag]!.body, isNot(contains('·')));
        expect(byId[noBag]!.body, isNotEmpty);
      },
    );

    test('a locale change re-texts the pending reminder, same time', () async {
      final id = await newBrew();
      await startWith();
      reminders.setL10n(lookupAppLocalizations(const Locale('it')));
      expect(scheduler.scheduled, hasLength(2));
      final it = lookupAppLocalizations(const Locale('it'));
      expect(scheduler.scheduled.last.id, id);
      expect(scheduler.scheduled.last.title, it.reminderTitle);
      expect(scheduler.scheduled.last.channelName, it.reminderChannelName);
      expect(scheduler.scheduled.last.at, scheduler.scheduled.first.at);
    });

    test('the same texts again do not schedule twice', () async {
      await newBrew();
      await startWith();
      reminders.setL10n(l10n);
      reminders.onResume();
      expect(scheduler.scheduled, hasLength(1));
    });

    test(
      'editing the bag reschedules the same id and time with a new body',
      () async {
        final id = await newBrew();
        await startWith();
        final other = await fx.coffee(name: 'Sidamo');
        final otherLot = await fx.lot(other);
        await (db.update(db.brews)..where((t) => t.id.equals(id))).write(
          BrewsCompanion(lotId: Value(otherLot)),
        );
        await settle();
        expect(scheduler.scheduled, hasLength(2));
        expect(scheduler.scheduled.last.id, id);
        expect(scheduler.scheduled.last.at, scheduler.scheduled.first.at);
        expect(scheduler.scheduled.last.body, startsWith('Sidamo · '));
        expect(scheduler.cancelled, isEmpty);
      },
    );

    test(
      'nothing is scheduled before setL10n, whatever else happens',
      () async {
        await newBrew();
        reminders.start();
        reminders.setMinutes(30);
        reminders.onResume();
        await settle();
        expect(scheduler.scheduled, isEmpty);
        expect(scheduler.cancelled, isEmpty);
        expect(timers.all, isEmpty);
      },
    );
  });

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

    test('turning it on again schedules what is pending', () async {
      await newBrew();
      reminders.setMinutes(0);
      await startWith();
      expect(scheduler.scheduled, isEmpty);
      reminders.setMinutes(15);
      expect(scheduler.scheduled, hasLength(1));
    });

    test(
      '15 to 30 reschedules at the new time and re-arms the timer',
      () async {
        final id = await newBrew();
        await startWith();
        reminders.setMinutes(30);
        expect(scheduler.scheduled.last.id, id);
        expect(
          scheduler.scheduled.last.at,
          created.add(const Duration(minutes: 30)),
        );
        expect(timers.active!.duration, const Duration(minutes: 29));
        expect(timers.pending, hasLength(1));
      },
    );

    test('30 to 10 with the new due time already passed cancels', () async {
      final id = await newBrew();
      reminders.setMinutes(30);
      await startWith();
      now = created.add(const Duration(minutes: 12));
      reminders.setMinutes(10);
      // Spec: the new due time already passed, so the old 30 min notification
      // must be cancelled and no timer may stay armed for it.
      expect(prompts, isEmpty);
      expect(scheduler.cancelled, [id]);
      expect(timers.pending, isEmpty);
    });

    test('setting the same minutes is a no-op', () async {
      await newBrew();
      await startWith();
      reminders.setMinutes(15);
      expect(scheduler.scheduled, hasLength(1));
      expect(scheduler.cancelled, isEmpty);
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

    test('rating cancels the timer too', () async {
      final id = await newBrew();
      await startWith();
      await RatingsRepository(db).save(id, const RatingDraft(overall: 8));
      await settle();
      expect(timers.pending, isEmpty);
    });

    test('rating then deleting the rating schedules again', () async {
      final id = await newBrew();
      await startWith();
      final ratings = RatingsRepository(db);
      await ratings.save(id, const RatingDraft(overall: 8));
      await settle();
      await ratings.delete(id);
      await settle();
      expect(scheduler.scheduled.map((s) => s.id), [id, id]);
    });

    test('the timer is armed for the earliest due brew', () async {
      await newBrew();
      await fx.brew(
        null,
        10,
        createdAt: created.add(const Duration(minutes: 3)),
      );
      await startWith();
      expect(timers.active!.duration, const Duration(minutes: 14));
    });

    test('markHandled does not come back on the next emission', () async {
      final id = await newBrew();
      await startWith();
      reminders.markHandled(id);
      await fx.brew(
        null,
        10,
        createdAt: created.add(const Duration(minutes: 2)),
      );
      await settle();
      expect(scheduler.scheduled.where((s) => s.id == id), hasLength(1));
      expect(scheduler.cancelled, [id]);
    });

    test(
      'cancelAll cancels everything and the stream schedules it again',
      () async {
        final id = await newBrew();
        await startWith();
        await reminders.cancelAll();
        expect(scheduler.cancelled, [id]);
        expect(timers.pending, isEmpty);
        reminders.onResume();
        expect(scheduler.scheduled.where((s) => s.id == id), hasLength(2));
      },
    );

    test(
      'dispose leaves the system notifications and stops the timer',
      () async {
        await newBrew();
        await startWith();
        reminders.dispose();
        expect(scheduler.cancelled, isEmpty);
        expect(timers.pending, isEmpty);
      },
    );
  });

  group('due time', () {
    test('foreground at due: exactly one prompt, then cancelled', () async {
      final id = await newBrew();
      await startWith();
      foreground = true;
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      reminders.onResume();
      await settle();
      expect(prompts.map((e) => e.brew.id), [id]);
      expect(scheduler.cancelled, [id]);
      expect(timers.pending, isEmpty);
    });

    test('resume within a minute of due still prompts', () async {
      final id = await newBrew();
      await startWith();
      now = created.add(const Duration(minutes: 15, seconds: 30));
      foreground = true;
      reminders.onResume();
      await settle();
      expect(prompts.map((e) => e.brew.id), [id]);
    });

    test('resume 2 minutes after due gives no prompt', () async {
      await newBrew();
      await startWith();
      now = created.add(const Duration(minutes: 17));
      foreground = true;
      reminders.onResume();
      await settle();
      expect(prompts, isEmpty);
      expect(scheduler.cancelled, isEmpty);
    });

    test('due in the background: no prompt, no cancel', () async {
      await newBrew();
      await startWith();
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      await settle();
      expect(prompts, isEmpty);
      expect(scheduler.cancelled, isEmpty);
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

    test('a brew already due at restart is settled: a longer delay sends '
        'nothing', () async {
      final coffee = await fx.coffee(name: 'Guji');
      final lot = await fx.lot(coffee);
      now = created.add(const Duration(minutes: 20));
      await fx.brew(lot, 15, createdAt: created);
      await startWith();
      expect(scheduler.scheduled, isEmpty);
      reminders.setMinutes(30);
      await settle();
      expect(scheduler.scheduled, isEmpty);
      expect(timers.pending, isEmpty);
    });

    test('brews older than the maximum delay are not even watched', () async {
      await newBrew();
      now = created.add(const Duration(days: 2));
      reminders.setMinutes(maxRatingReminderMinutes);
      await startWith();
      expect(scheduler.scheduled, isEmpty);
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

    test(
      'raising the delay after an in-app prompt never reschedules',
      () async {
        await start15();
        foreground = true;
        now = created.add(const Duration(minutes: 15));
        timers.fireNext();
        await settle();
        expect(prompts, hasLength(1));
        reminders.setMinutes(60);
        expect(scheduler.scheduled, hasLength(1));
        expect(prompts, hasLength(1));
      },
    );

    test('a new delay that already passed settles and cancels', () async {
      final id = await start15();
      now = created.add(const Duration(minutes: 10));
      reminders.setMinutes(5);
      expect(scheduler.cancelled, [id]);
      expect(scheduler.scheduled, hasLength(1));
      expect(timers.pending, isEmpty);
      // Settled: raising the delay again does not bring it back.
      reminders.setMinutes(30);
      expect(scheduler.scheduled, hasLength(1));
    });

    test('settled ids are not rescheduled by later emissions', () async {
      await start15();
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      await settle();
      reminders.setMinutes(30);
      // A new brew makes the stream emit again with the settled one inside.
      await fx.brew(
        null,
        10,
        createdAt: created.add(const Duration(minutes: 16)),
      );
      await settle();
      expect(scheduler.scheduled.map((s) => s.at), [
        created.add(const Duration(minutes: 15)),
        created.add(const Duration(minutes: 46)),
      ]);
    });

    test('a later brew still schedules normally', () async {
      await start15();
      now = created.add(const Duration(minutes: 15));
      timers.fireNext();
      await settle();
      reminders.setMinutes(30);
      now = created.add(const Duration(minutes: 20));
      final later = await fx.brew(null, 10, createdAt: now);
      await settle();
      expect(scheduler.scheduled, hasLength(2));
      expect(scheduler.scheduled.last.id, later);
      expect(scheduler.scheduled.last.at, now.add(const Duration(minutes: 30)));
      expect(timers.active, isNotNull);
    });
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

    test('an Error is not swallowed, an Exception is', () async {
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        final bad = _FailingScheduler(error: StateError('bug'));
        final r = RatingReminders(
          scheduler: bad,
          unratedSince: repo.watchUnratedSince,
          isForeground: () => false,
          minutes: 15,
          now: () => now,
          startTimer: timers.startTimer,
        );
        addTearDown(r.dispose);
        await newBrew();
        r
          ..setL10n(l10n)
          ..start();
        await settle();
        await settle();
      }, (e, _) => uncaught.add(e));
      expect(uncaught.single, isA<StateError>());

      uncaught.clear();
      await runZonedGuarded(() async {
        final r = RatingReminders(
          scheduler: _FailingScheduler(),
          unratedSince: repo.watchUnratedSince,
          isForeground: () => false,
          minutes: 15,
          now: () => now,
          startTimer: timers.startTimer,
        );
        addTearDown(r.dispose);
        r
          ..setL10n(l10n)
          ..start();
        await settle();
        await settle();
      }, (e, _) => uncaught.add(e));
      expect(uncaught, isEmpty);
    });
  });
}

class _FailingScheduler extends FakeReminderScheduler {
  _FailingScheduler({this.error});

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
