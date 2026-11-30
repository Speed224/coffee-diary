import 'dart:async';

import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/rating_reminders.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

/// A timer that fires only when the test says so.
class _ManualTimer implements Timer {
  _ManualTimer(this.duration, this.callback);
  final Duration duration;
  final void Function() callback;
  @override
  bool isActive = true;
  @override
  int get tick => 0;
  @override
  void cancel() => isActive = false;
}

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late BrewsRepository repo;
  late FakeReminderScheduler scheduler;
  late RatingReminders reminders;
  late DateTime now;
  late bool foreground;
  final timers = <_ManualTimer>[];
  final prompts = <BrewEntry>[];
  final created = DateTime.utc(2026, 4, 1, 9);

  _ManualTimer? active() => timers.where((t) => t.isActive).lastOrNull;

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
      startTimer: (d, cb) {
        final t = _ManualTimer(d, cb);
        timers.add(t);
        return t;
      },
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
      active()!.callback();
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
    active()!.callback();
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
}
