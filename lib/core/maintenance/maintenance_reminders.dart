import 'dart:async';

import '../l10n/l10n.dart';
import '../platform/reminder_scheduler.dart';
import 'maintenance_math.dart';

/// Notification id prefix of a maintenance item; the tap dispatcher and the
/// iOS foreground presentation key off it (ADR-0057).
const String maintenanceNotificationPrefix = 'maintenance:';

/// The notification id of maintenance item [itemId].
String maintenanceNotificationId(String itemId) =>
    '$maintenanceNotificationPrefix$itemId';

/// Keeps the system notifications in step with the maintenance items
/// (ADR-0057), shaped like `RatingReminders`.
///
/// Reactive: the notification of an item is derived from its status. Every
/// item whose `notifyAt` (first 09:00 local at or after it is due) is in the
/// future is scheduled once; items that are gone, done or moved, and every
/// item while the notifications switch is off, are cancelled (pending and
/// delivered). Items whose time passed are not scheduled again: delivered
/// already, or shown as due in the list. Clock, timer and scheduler are
/// injected, so this runs in unit tests without devices.
class MaintenanceReminders {
  /// Creates the service; call [start] to begin watching.
  MaintenanceReminders({
    required ReminderScheduler scheduler,
    required Stream<List<MaintenanceStatus>> statuses,
    bool enabled = true,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? startTimer,
  }) {
    _scheduler = scheduler;
    _statuses = statuses;
    _enabled = enabled;
    _now = now ?? DateTime.now;
    _startTimer = startTimer ?? Timer.new;
  }

  late final ReminderScheduler _scheduler;
  late final Stream<List<MaintenanceStatus>> _statuses;
  late final DateTime Function() _now;
  late final Timer Function(Duration, void Function()) _startTimer;

  /// What is pending in the system, per notification id.
  final Map<String, _Scheduled> _scheduled = {};

  /// The notification time each item had at the last sync (null = none);
  /// a change means the cycle ended or moved, so the old notification goes.
  final Map<String, DateTime?> _seen = {};

  StreamSubscription<List<MaintenanceStatus>>? _subscription;
  Timer? _timer;
  List<MaintenanceStatus> _items = const [];
  Map<String, String> _grinderNames = const {};
  AppLocalizations? _l10n;
  late bool _enabled;
  bool _disposed = false;

  /// Starts watching the items.
  void start() {
    if (_subscription != null || _disposed) return;
    _subscription = _statuses.listen((items) {
      _items = items;
      _sync();
    });
  }

  /// The notifications master switch; off cancels everything.
  void setEnabled({required bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    _sync();
  }

  /// Sets the texts (and re-texts pending ones on a locale change).
  void setL10n(AppLocalizations l10n) {
    _l10n = l10n;
    _sync();
  }

  /// Grinder names by id, for the notification body.
  void setGrinderNames(Map<String, String> names) {
    _grinderNames = names;
    _sync();
  }

  /// The app came back to the foreground.
  void onResume() => _sync();

  /// Cancels every notification (before a replace-import wipes the data);
  /// the stream schedules again what is still pending.
  Future<void> cancelAll() async {
    final ids = {..._seen.keys, ..._scheduled.keys};
    _seen.clear();
    _scheduled.clear();
    _timer?.cancel();
    _timer = null;
    await Future.wait([for (final id in ids) _safe(_scheduler.cancel(id))]);
  }

  /// Stops watching; scheduled system notifications stay.
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _timer?.cancel();
    _timer = null;
  }

  void _sync() {
    final l10n = _l10n;
    if (_disposed || l10n == null) return;
    final now = _now();
    final present = <String>{};
    for (final s in _items) {
      final id = maintenanceNotificationId(s.item.id);
      present.add(id);
      final notifyAt = _enabled ? s.notifyAt : null;
      final known = _seen.containsKey(id);
      final before = _seen[id];
      final pending = _scheduled[id];
      _seen[id] = notifyAt;
      if (notifyAt != null && notifyAt.isAfter(now)) {
        final grinder = _grinderNames[s.item.grinderId];
        final next = _Scheduled(
          at: notifyAt,
          title: l10n.maintenanceNotificationTitle,
          body: [s.item.name, ?grinder].join(' · '),
        );
        if (pending != null && pending.sameAs(next)) continue;
        // Nothing pending: clear a delivered notification of an earlier run or
        // cycle (the item may have been done since).
        if (pending == null) _cancel(id);
        _scheduled[id] = next;
        _safe(
          _scheduler.schedule(
            id: id,
            at: notifyAt,
            title: next.title,
            body: next.body,
            channelName: l10n.maintenanceChannelName,
            channelId: maintenanceChannelId,
          ),
        );
        continue;
      }
      // Not (or no longer) schedulable.
      _scheduled.remove(id);
      if (pending != null && notifyAt == pending.at) continue; // delivered
      if (pending != null || (known ? before != notifyAt : notifyAt == null)) {
        _cancel(id);
      }
    }
    // Deleted since the last sync.
    for (final id in _seen.keys.toList()) {
      if (present.contains(id)) continue;
      _seen.remove(id);
      _scheduled.remove(id);
      _cancel(id);
    }
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || _scheduled.isEmpty) return;
    final earliest = _scheduled.values
        .map((s) => s.at)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    _timer = _startTimer(earliest.difference(_now()), _sync);
  }

  void _cancel(String id) => _safe(_scheduler.cancel(id));

  Future<void> _safe(Future<void> call) =>
      call.catchError((Object _) {}, test: (e) => e is Exception);
}

class _Scheduled {
  const _Scheduled({required this.at, required this.title, required this.body});

  final DateTime at;
  final String title;
  final String body;

  bool sameAs(_Scheduled o) => at == o.at && title == o.title && body == o.body;
}
