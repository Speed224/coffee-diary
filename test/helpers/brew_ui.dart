import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/keep_awake.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'equipment_ui.dart';
import 'fake_brew_clock.dart';
import 'fake_keep_awake.dart';
import 'fake_reminder_scheduler.dart';
import 'fake_timer_cues.dart';
import 'fixtures.dart';
import 'pump_app.dart';
import 'test_db.dart';

/// Shared setup and actions for the brew flow and phone tests.

/// Haptics and click sounds seen on `SystemChannels.platform`.
class PlatformLog {
  /// Haptic types such as `HapticFeedbackType.heavyImpact` (`vibrate` for
  /// a plain vibration, e.g. a long press), in order.
  final List<String> haptics = [];

  /// Number of `SystemSound.play` calls.
  int sounds = 0;

  /// Forgets what was seen so far. Material taps (FAB, pickers) click on
  /// Android, so tests clear the log right before the timer taps.
  void clear() {
    haptics.clear();
    sounds = 0;
  }
}

/// Mocks `SystemChannels.platform` (the feedback futures never complete
/// without a handler) and records haptics and sounds; reset on teardown.
PlatformLog mockPlatformChannel() {
  final log = PlatformLog();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      log.haptics.add(call.arguments as String? ?? 'vibrate');
    } else if (call.method == 'SystemSound.play') {
      log.sounds++;
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return log;
}

/// The real app on an in-memory DB with a fake timer clock and keep-awake.
class BrewRig {
  BrewRig._(
    this.tester,
    this.db,
    this.clock,
    this.awake,
    this.platform,
    this.cues,
    this.scheduler,
  ) : fx = Fixtures(db);

  /// The tester driving the app.
  final WidgetTester tester;

  /// The in-memory database.
  final AppDatabase db;

  /// The timer clock (start 2026-03-01 08:00 UTC unless given).
  final FakeBrewClock clock;

  /// Records the keep-awake calls.
  final FakeKeepAwake awake;

  /// Haptics and sounds.
  final PlatformLog platform;

  /// Records the timer cues (no native channel in widget tests).
  final FakeTimerCues cues;

  /// Records the reminder calls (no native channel in widget tests).
  final FakeReminderScheduler scheduler;

  /// Raw row builders on [db].
  final Fixtures fx;

  /// Pumps the app. Seed with [seed] before it starts (the DB is shared).
  static Future<BrewRig> pump(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
    FakeBrewClock? clock,
    FakeReminderScheduler? scheduler,
    bool phone = false,
    List<Override> overrides = const [],
    Future<void> Function(Fixtures fx)? seed,
  }) async {
    if (phone) {
      usePhoneView(tester);
    } else {
      useTallView(tester);
    }
    final platform = mockPlatformChannel();
    final db = createTestDb();
    await seed?.call(Fixtures(db));
    final fakeClock = clock ?? FakeBrewClock();
    final awake = FakeKeepAwake();
    final cues = FakeTimerCues();
    final reminders = scheduler ?? FakeReminderScheduler();
    await pumpCoffeeDiary(
      tester,
      db: db,
      settings: settings,
      scheduler: reminders,
      cues: cues,
      overrides: [
        brewClockProvider.overrideWithValue(fakeClock),
        keepAwakeProvider.overrideWithValue(awake),
        ...overrides,
      ],
    );
    return BrewRig._(tester, db, fakeClock, awake, platform, cues, reminders);
  }

  /// Every stored brew, oldest first.
  Future<List<Brew>> brews() => db.select(db.brews).get();

  /// The only stored brew.
  Future<Brew> onlyBrew() async {
    final all = await brews();
    expect(all, hasLength(1));
    return all.single;
  }

  /// Taps the shell FAB (New brew) and settles.
  Future<void> openNewBrew() =>
      tapAndSettle(tester, find.byType(FloatingActionButton));

  /// Types a decimal into the field [label].
  Future<void> type(String label, String text) => typeInto(tester, label, text);

  /// The button named [label]: a labelled filled button, else an icon-only
  /// one by its tooltip (every timer button, R8).
  Finder button(String label) {
    final labelled = find.ancestor(
      of: find.text(label),
      matching: find.bySubtype<FilledButton>(),
    );
    // Icon-only buttons (Save) are named by their tooltip.
    return labelled.evaluate().isNotEmpty ? labelled : find.byTooltip(label);
  }

  /// Waits [after] on the fake clock (and the ticker), then taps the timer
  /// button [label]. Waits past the 500 ms tap guard by default.
  Future<void> tapTimer(
    String label, {
    Duration after = const Duration(seconds: 1),
  }) async {
    clock.advance(after);
    await tester.pump(after);
    final started = label == 'Start timer' || label == 'Avvia timer';
    await tester.tap(button(label));
    await tester.pump(const Duration(milliseconds: 50));
    if (started) startedAt = clock.now();
  }

  /// The wall time of the last Start tap (what `brewedAt` must equal).
  DateTime? startedAt;

  /// Taps Save (secondary before start, pill after stop) and settles; the
  /// timer must not be running.
  Future<void> save({String label = 'Save'}) async {
    clock.advance(const Duration(seconds: 1));
    await tester.tap(button(label));
    await tester.pumpAndSettle();
  }

  /// Picks the choice whose text contains [text] in the picker [label].
  Future<void> pick(String label, String text) async {
    await tapPicker(tester, label);
    await tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining(text),
      ),
    );
  }

  /// Finds [text] inside the picker [label] (its value or helper line).
  Finder inPicker(String label, String text, {bool partial = false}) =>
      find.descendant(
        of: find.widgetWithText(PickerField, label),
        matching: partial ? find.textContaining(text) : find.text(text),
      );

  /// Current text of the field [label].
  String fieldText(String label) =>
      tester.widget<TextFormField>(fieldOf(label)).controller!.text;

  /// Opens the edit-times page from the bar (idle: the caption; else [time]).
  Future<void> openTimes({String? time}) =>
      tapAndSettle(tester, find.text(time ?? 'Tap to enter times'));

  /// Runs a V60 timer: start, end the bloom water after [bloomWater], end the
  /// bloom after [bloomRest], then each pour (wait before it, how long it
  /// runs), then Pause after [pauseAfter].
  Future<void> runV60({
    Duration bloomWater = const Duration(seconds: 10),
    Duration bloomRest = const Duration(seconds: 20),
    List<(Duration, Duration)> pours = const [
      (Duration(seconds: 5), Duration(seconds: 25)),
      (Duration(seconds: 10), Duration(seconds: 25)),
    ],
    Duration pauseAfter = const Duration(seconds: 20),
  }) async {
    await tapTimer('Start timer');
    await tapTimer('End pour', after: bloomWater);
    await tapTimer('End blooming', after: bloomRest);
    for (final (wait, run) in pours) {
      await tapTimer('Start pour', after: wait);
      await tapTimer('End pour', after: run);
    }
    await tapTimer('Pause', after: pauseAfter);
  }
}
