import 'dart:async';

import '../brew/brew_labels.dart';
import '../brew/brews_repository.dart';
import '../equipment/method_labels.dart';
import '../l10n/l10n.dart';
import '../platform/reminder_scheduler.dart';
import '../settings/app_settings.dart';

/// Keeps the system reminders in step with the unrated recent brews
/// (ADR-0017).
///
/// Reactive: the reminder of a brew is derived, never stored. A brew is due
/// at `createdAt + minutes`; every unrated brew not yet due is scheduled,
/// rated or deleted ones are cancelled, and `minutes == 0` cancels all.
/// Clock, timers, foreground state and scheduler are injected, so this runs
/// in unit tests without devices.
class RatingReminders {
  /// Creates the service; call [start] to begin watching.
  RatingReminders({
    required ReminderScheduler scheduler,
    required Stream<List<BrewEntry>> Function(DateTime since) unratedSince,
    required bool Function() isForeground,
    int minutes = 0,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? startTimer,
  }) {
    _scheduler = scheduler;
    _unratedSince = unratedSince;
    _isForeground = isForeground;
    _minutes = minutes;
    _now = now ?? DateTime.now;
    _startTimer = startTimer ?? Timer.new;
  }

  /// How late a reminder may be and still show as an in-app prompt.
  static const Duration promptGrace = Duration(minutes: 1);

  late final ReminderScheduler _scheduler;
  late final Stream<List<BrewEntry>> Function(DateTime since) _unratedSince;
  late final bool Function() _isForeground;
  late final DateTime Function() _now;
  late final Timer Function(Duration, void Function()) _startTimer;

  final Map<String, _Scheduled> _scheduled = {};
  final Set<String> _handled = {};

  /// Brews whose reminder came due (delivered or shown in-app) in this
  /// process: never scheduled again, e.g. when the delay is raised later.
  /// Memory-only: after a restart the delivery state is unknown, so a raised
  /// delay may re-send a reminder that was already delivered.
  final Set<String> _settled = {};
  final StreamController<BrewEntry> _prompts =
      StreamController<BrewEntry>.broadcast();

  StreamSubscription<List<BrewEntry>>? _subscription;
  Timer? _timer;
  List<BrewEntry> _entries = const [];
  AppLocalizations? _l10n;
  late int _minutes;
  bool _disposed = false;

  /// Requests to show the in-app prompt for a brew that came due while the
  /// app was open.
  Stream<BrewEntry> get prompts => _prompts.stream;

  /// Starts watching the unrated brews of the last
  /// [maxRatingReminderMinutes] minutes.
  void start() {
    if (_subscription != null || _disposed) return;
    final since = _now().subtract(
      const Duration(minutes: maxRatingReminderMinutes),
    );
    _subscription = _unratedSince(since).listen((entries) {
      _entries = entries;
      _sync();
    });
  }

  /// Applies the delay setting; 0 turns the reminders off.
  void setMinutes(int minutes) {
    if (minutes == _minutes) return;
    _minutes = minutes;
    _sync();
  }

  /// Sets the texts (and re-texts pending reminders on a locale change).
  void setL10n(AppLocalizations l10n) {
    _l10n = l10n;
    _sync();
  }

  /// The app came back to the foreground.
  void onResume() => _sync();

  /// The rating screen of [brewId] was opened: cancel its reminder (also the
  /// delivered notification) and never schedule it again in this process.
  void markHandled(String brewId) {
    _handled.add(brewId);
    _scheduled.remove(brewId);
    _cancel(brewId);
    _arm();
  }

  /// Cancels every reminder (before a replace-import wipes the data); the
  /// stream schedules again what is still pending.
  Future<void> cancelAll() async {
    final ids = _scheduled.keys.toList();
    _scheduled.clear();
    _timer?.cancel();
    _timer = null;
    await Future.wait([for (final id in ids) _safe(_scheduler.cancel(id))]);
  }

  /// Stops watching; scheduled system notifications stay.
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    _prompts.close();
  }

  void _sync() {
    final l10n = _l10n;
    if (_disposed || l10n == null) return;
    final now = _now();

    if (_minutes <= 0) {
      for (final id in _scheduled.keys) {
        _cancel(id);
      }
      _scheduled.clear();
      _timer?.cancel();
      _timer = null;
      return;
    }

    final delay = Duration(minutes: _minutes);
    final present = <String>{};
    for (final e in _entries) {
      final id = e.brew.id;
      if (_handled.contains(id) || _settled.contains(id)) continue;
      present.add(id);
      final due = e.brew.createdAt.add(delay);
      if (!due.isAfter(now)) {
        // Due under the current delay: settled, so raising the delay later
        // never re-sends it (also after a restart). If the delay changed and
        // the new time has passed, drop the old one; an unchanged time that
        // came due is handled below.
        _settled.add(id);
        if (_scheduled[id] case final old? when old.due != due) {
          _scheduled.remove(id);
          _cancel(id);
        }
        continue;
      }
      final next = _Scheduled(
        due: due,
        title: l10n.reminderTitle,
        body: [
          brewTitle(l10n, e),
          if (e.parts.isNotEmpty) methodLabel(l10n, e.method),
        ].join(' · '),
        entry: e,
      );
      final old = _scheduled[id];
      if (old == null || !old.sameAs(next)) {
        _scheduled[id] = next;
        _safe(
          _scheduler.schedule(
            id: id,
            at: due,
            title: next.title,
            body: next.body,
            channelName: l10n.reminderChannelName,
          ),
        );
      } else {
        _scheduled[id] = next;
      }
    }

    // Rated or deleted since scheduling.
    for (final id in _scheduled.keys.toList()) {
      if (!present.contains(id)) {
        _scheduled.remove(id);
        _cancel(id);
      }
    }

    // Due: the system notification is delivered; in the foreground the
    // in-app prompt replaces it.
    for (final id in _scheduled.keys.toList()) {
      final item = _scheduled[id]!;
      if (item.due.isAfter(now)) continue;
      _scheduled.remove(id);
      _settled.add(id);
      if (_isForeground() && now.difference(item.due) <= promptGrace) {
        _cancel(id);
        _prompts.add(item.entry);
      }
    }
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || _scheduled.isEmpty) return;
    final now = _now();
    final earliest = _scheduled.values
        .map((s) => s.due)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    _timer = _startTimer(earliest.difference(now), _sync);
  }

  void _cancel(String id) => _safe(_scheduler.cancel(id));

  Future<void> _safe(Future<void> call) =>
      call.catchError((Object _) {}, test: (e) => e is Exception);
}

class _Scheduled {
  const _Scheduled({
    required this.due,
    required this.title,
    required this.body,
    required this.entry,
  });

  final DateTime due;
  final String title;
  final String body;
  final BrewEntry entry;

  bool sameAs(_Scheduled o) =>
      due == o.due && title == o.title && body == o.body;
}
