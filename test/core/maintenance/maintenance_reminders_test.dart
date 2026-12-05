import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/maintenance/maintenance_reminders.dart';
import 'package:coffee_diary/core/maintenance/maintenance_repository.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late MaintenanceRepository repo;
  late FakeReminderScheduler scheduler;
  late MaintenanceReminders reminders;
  late DateTime now;
  final timers = FakeTimers();
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    db = createTestDb();
    fx = Fixtures(db);
    now = DateTime(2026, 11, 20, 12);
    repo = MaintenanceRepository(db, now: () => now);
    scheduler = FakeReminderScheduler();
    timers.clear();
    reminders = MaintenanceReminders(
      scheduler: scheduler,
      statuses: repo.watchAll(() => now),
      now: () => now,
      startTimer: timers.startTimer,
    )..setL10n(l10n);
    addTearDown(reminders.dispose);
  });

  Future<MaintenanceItem> daysItem({int days = 30}) => repo.insert(
    MaintenanceDraft(
      name: 'Descale',
      intervalDays: days,
      lastDoneAt: DateTime(2026, 11, 1, 12).toUtc(),
    ),
  );

  test('schedules a days item at 09:00 on its due day, once', () async {
    final item = await daysItem();
    reminders.start();
    await settle();
    expect(scheduler.scheduled, hasLength(1));
    final s = scheduler.scheduled.single;
    expect(s.id, 'maintenance:${item.id}');
    expect(s.at, DateTime(2026, 12, 1, 9));
    expect(s.title, l10n.maintenanceNotificationTitle);
    expect(s.body, 'Descale');
    expect(s.channelId, 'maintenance');
    expect(s.channelName, l10n.maintenanceChannelName);
    // The same state again schedules nothing new.
    reminders.onResume();
    await settle();
    expect(scheduler.scheduled, hasLength(1));
  });

  test('the body names the grinder', () async {
    final grinder = await fx.grinder(name: 'Comandante');
    await repo.insert(
      MaintenanceDraft(
        name: 'Clean',
        grinderId: grinder,
        intervalDays: 5,
        lastDoneAt: now.toUtc(),
      ),
    );
    reminders
      ..setGrinderNames({grinder: 'Comandante'})
      ..start();
    await settle();
    expect(scheduler.scheduled.single.body, 'Clean · Comandante');
  });

  test('a notify time in the past is not scheduled again', () async {
    await daysItem(days: 10); // due 11 Nov, notified long ago
    reminders.start();
    await settle();
    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.cancelled, isEmpty);
  });

  test('the master switch off cancels, on schedules again', () async {
    final item = await daysItem();
    reminders.start();
    await settle();
    scheduler.cancelled.clear();
    reminders.setEnabled(enabled: false);
    await settle();
    expect(scheduler.cancelled, ['maintenance:${item.id}']);
    reminders.setEnabled(enabled: false); // no change, no second cancel
    await settle();
    expect(scheduler.cancelled, hasLength(1));
    reminders.setEnabled(enabled: true);
    await settle();
    expect(scheduler.scheduled, hasLength(2));
  });

  test('Done today moves the time and clears a delivered one', () async {
    final item = await daysItem(days: 10); // already delivered
    reminders.start();
    await settle();
    scheduler.cancelled.clear();
    await repo.markDone(item.id);
    await settle();
    expect(scheduler.cancelled, ['maintenance:${item.id}']);
    expect(scheduler.scheduled.single.at, DateTime(2026, 11, 30, 9));
  });

  test('deleting an item cancels its notification', () async {
    final item = await daysItem();
    reminders.start();
    await settle();
    await repo.delete(item.id);
    await settle();
    expect(scheduler.cancelled, contains('maintenance:${item.id}'));
  });

  test('a kg item crossed while open is scheduled at once', () async {
    final lot = await fx.lot(await fx.coffee());
    final grinder = await fx.grinder(name: 'Niche');
    await repo.insert(
      MaintenanceDraft(
        name: 'Clean',
        grinderId: grinder,
        intervalGrams: 100,
        lastDoneAt: DateTime(2026, 11, 20, 6).toUtc(),
      ),
    );
    reminders.start();
    await settle();
    expect(scheduler.scheduled, isEmpty);
    now = DateTime(2026, 11, 20, 10);
    await fx.brew(lot, 100, grinderId: grinder, brewedAt: now.toUtc());
    await settle();
    // Crossed at 10:00: the next 09:00.
    expect(scheduler.scheduled.single.at, DateTime(2026, 11, 21, 9));
  });

  test('cancelAll cancels what was scheduled', () async {
    final item = await daysItem();
    reminders.start();
    await settle();
    await reminders.cancelAll();
    expect(scheduler.cancelled, contains('maintenance:${item.id}'));
  });

  test('a tapped maintenance id opens the list, others the rating', () {
    expect(notificationTapRoute('maintenance:abc'), AppRoutes.maintenance);
    expect(notificationTapRoute('brew-1'), AppRoutes.brewRate('brew-1'));
  });
}
