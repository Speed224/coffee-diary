import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/db/app_database.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/depletion.dart';
import '../../../core/stock/depletion_prompt.dart';

/// Saves the brew form's [draft]: creates a brew at [startedAt] (or now), or
/// updates [stored]; then asks about an emptied bag and closes the form.
Future<void> saveBrew(
  BuildContext context,
  WidgetRef ref,
  BrewDraft draft, {
  required Brew? stored,
  required DateTime? startedAt,
}) async {
  final repo = ref.read(brewsRepositoryProvider);
  // Asked for after the first reminder-enabled brew; read before awaiting.
  final scheduler = ref.read(reminderSchedulerProvider);
  final askPermission =
      stored == null && ref.read(settingsProvider).activeReminderMinutes > 0;
  final DepletionResult depletion;
  if (stored == null) {
    depletion = (await repo.create(draft, brewedAt: startedAt)).depletion;
  } else {
    depletion = await repo.update(stored.id, draft);
  }
  if (!context.mounted) {
    if (askPermission) unawaited(scheduler.request());
    return;
  }
  await resolveDepletion(context, ref, depletion);
  // Not awaited: the system prompt must not delay closing the form (R12).
  if (askPermission) unawaited(scheduler.request());
  if (context.mounted) context.pop();
}
