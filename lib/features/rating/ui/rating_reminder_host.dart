import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../app/routes.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/maintenance/maintenance_providers.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/ui/snack.dart';

/// Runs the rating and maintenance reminder services for the whole app
/// (ADR-0017, ADR-0057).
///
/// Starts it, keeps its texts in the current locale, shows the in-app prompt
/// while the app is open, and opens the rating screen when a notification is
/// tapped (cold start and while running).
class RatingReminderHost extends ConsumerStatefulWidget {
  /// Wraps [child], normally the router's navigator.
  const RatingReminderHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  @override
  ConsumerState<RatingReminderHost> createState() => _RatingReminderHostState();
}

class _RatingReminderHostState extends ConsumerState<RatingReminderHost> {
  /// How long the in-app prompt stays.
  static const Duration _promptDuration = Duration(seconds: 10);

  late final AppLifecycleListener _lifecycle;
  StreamSubscription<BrewEntry>? _prompts;
  StreamSubscription<void>? _taps;

  @override
  void initState() {
    super.initState();
    final reminders = ref.read(ratingRemindersProvider);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        reminders.onResume();
        ref.read(maintenanceRemindersProvider).onResume();
        ref.invalidate(notificationsEnabledProvider);
        unawaited(_openTapped());
      },
    );
    _prompts = reminders.prompts.listen(_showPrompt);
    _taps = ref
        .read(reminderSchedulerProvider)
        .tapped
        .listen((_) => unawaited(_openTapped()));
    reminders.start();
    ref.read(maintenanceRemindersProvider).start();
    unawaited(_openTapped());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ref.read(ratingRemindersProvider).setL10n(context.l10n);
    ref.read(maintenanceRemindersProvider).setL10n(context.l10n);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_prompts?.cancel());
    unawaited(_taps?.cancel());
    super.dispose();
  }

  /// Opens what the tapped notification is about, if any (the rating screen
  /// of a brew or the maintenance list).
  Future<void> _openTapped() async {
    final id = await ref.read(reminderSchedulerProvider).takeTap();
    if (id == null || !mounted) return;
    unawaited(ref.read(routerProvider).push(notificationTapRoute(id)));
  }

  /// Known limit: the snack bar shows even while a modal sheet or dialog is
  /// open, so it sits behind the barrier until that closes (it lasts
  /// [_promptDuration]; the system notification is not affected).
  void _showPrompt(BrewEntry entry) {
    if (!mounted) return;
    final l10n = context.l10n;
    snack(
      context,
      l10n.ratingPromptMessage(brewTitle(l10n, entry)),
      duration: _promptDuration,
      action: SnackBarAction(
        label: l10n.ratingRate,
        onPressed: () => unawaited(
          ref.read(routerProvider).push(AppRoutes.brewRate(entry.brew.id)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
