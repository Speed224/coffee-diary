import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_defaults.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/stock_providers.dart';
import 'brew_form.dart';

/// Logs a new brew, or edits brew [brewId] (spec m4 §3.3).
///
/// This wrapper waits for everything the form starts from and picks the
/// defaults (B2); the form itself reads them once.
class BrewFormScreen extends ConsumerWidget {
  const BrewFormScreen({this.brewId, super.key});

  final String? brewId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = brewId;
    if (id != null) {
      ref.listen(brewEntryProvider(id), (_, next) {
        if (next.hasValue && next.value == null) leaveMissing(context);
      });
    }
    final methods = ref.watch(brewMethodsProvider).value;
    final lastUsed = ref.watch(methodLastUsedProvider).value;
    final choices = ref.watch(lotChoicesProvider).value;
    final entry = id == null ? null : ref.watch(brewEntryProvider(id)).value;
    final waters = ref.watch(watersProvider).value;
    final diary = id == null
        ? ref.watch(diaryProvider).value
        : const <BrewEntry>[];
    if (methods == null ||
        methods.isEmpty ||
        lastUsed == null ||
        choices == null ||
        diary == null ||
        waters == null ||
        (id != null && entry == null)) {
      return Scaffold(appBar: AppBar());
    }
    final sorted = sortMethods(methods, l10n, lastUsed: lastUsed);
    final defaults = chooseBrewDefaults(
      sortedMethods: sorted,
      lastLotId: diary.firstOrNull?.brew.lotId,
      choices: choices,
      lastWaterId: diary.firstOrNull?.brew.waterId,
      waters: waters,
    );
    return BrewForm(
      entry: entry,
      initialMethodId: entry?.brew.methodId ?? defaults.methodId,
      initialLotId: entry == null ? defaults.lotId : entry.brew.lotId,
      initialWaterId: entry == null ? defaults.waterId : entry.brew.waterId,
    );
  }
}
