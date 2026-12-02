import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/record_actions.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/durations.dart';
import 'brew_actions.dart';
import 'widgets/rating_section.dart';

/// Everything stored about one brew; rate from the FAB (unrated) or edit the
/// rating from the icon next to its header, edit or delete from the menu.
class BrewDetailScreen extends ConsumerWidget {
  const BrewDetailScreen({required this.brewId, super.key});

  final String brewId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    ref.listen(brewEntryProvider(brewId), (_, next) {
      if (next.hasValue && next.value == null) leaveMissing(context);
    });
    final entry = ref.watch(brewEntryProvider(brewId)).value;
    final ratingState = ref.watch(ratingEntryProvider(brewId));
    if (entry == null || !ratingState.hasValue) {
      return Scaffold(appBar: AppBar());
    }
    final rating = ratingState.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(methodLabel(l10n, entry.method)),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: l10n.shareCardAction,
            onPressed: () => context.push(AppRoutes.brewShare(brewId)),
          ),
          RecordActionsButton(
            actions: brewActions(
              context,
              ref,
              brewId: brewId,
              rated: rating != null,
              detail: true,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Sizes.fabClearance),
        children: [
          ..._rows(context, entry),
          RatingSection(
            rating: rating,
            onEdit: () => context.push(AppRoutes.brewRate(brewId)),
          ),
        ],
      ),
      // Rated brews edit the rating from the icon next to its header.
      floatingActionButton: rating != null
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => context.push(AppRoutes.brewRate(brewId)),
              icon: const Icon(Icons.star_outline),
              label: Text(l10n.ratingRate),
            ),
      floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
    );
  }
}

Widget _tile(String label, String value, {VoidCallback? onTap}) => ListTile(
  title: Text(label),
  subtitle: Text(value),
  onTap: onTap,
  trailing: onTap == null ? null : const Icon(Icons.chevron_right),
);

String _time(int ms) => formatBrewDuration(Duration(milliseconds: ms));

/// Every stored value, also those the method no longer lists (B14).
List<Widget> _rows(BuildContext context, BrewEntry e) {
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final brew = e.brew;
  final timing = brew.timing;
  final ratio = brewEntryRatio(e);
  final coffee = e.coffee;
  return [
    ListTile(
      title: Text(
        DateFormat.yMMMEd(locale).add_Hm().format(brew.brewedAt.toLocal()),
      ),
    ),
    if (coffee != null)
      _tile(
        l10n.brewLotField,
        coffee.name,
        onTap: () => context.push(AppRoutes.coffee(coffee.id)),
      ),
    for (final f in BrewField.values)
      if (brewFieldValueText(
            l10n,
            brew.values,
            f,
            grinderLabel: e.grinder?.name,
          )
          case final text?)
        _tile(brewFieldLabel(l10n, f), text),
    if (ratio != null)
      ListTile(title: Text(l10n.brewRatioLabel(brewRatioText(l10n, ratio)))),
    if (e.water case final w?)
      _tile(
        l10n.fieldBrewWater,
        waterLine(l10n, locale, w),
        onTap: () => context.push(AppRoutes.waterEdit(w.id)),
      ),
    if (e.recipe != null) _tile(l10n.brewRecipe, e.recipe!.name),
    if (!timing.isEmpty) _timesBlock(context, timing),
    if (brew.notes != null) _tile(l10n.fieldNotes, brew.notes!),
  ];
}

/// The marks of [timing] in the shared times block, with splits.
Widget _timesBlock(BuildContext context, BrewTiming timing) {
  final l10n = context.l10n;
  final segments = timingSegments(timing);
  String? split(SegmentEnd kind, int ms) {
    final seg = segments
        .where((s) => s.kind == kind && s.endMs == ms)
        .firstOrNull;
    return seg == null ? null : l10n.brewSplit(_time(seg.endMs - seg.startMs));
  }

  final bloom = timing.bloomEndMs;
  final total = timing.totalMs;
  final tail = segments.where((s) => s.kind == SegmentEnd.end).firstOrNull;
  return Padding(
    padding: const EdgeInsets.all(Spacing.m),
    child: TimesBlock(
      bloom: bloom == null
          ? null
          : TimesRow(
              label: l10n.brewBloom,
              time: _time(bloom),
              split: split(SegmentEnd.bloom, bloom),
              icon: Icons.local_florist_outlined,
              tint: Theme.of(context).colorScheme.tertiary,
            ),
      pours: [
        for (final (i, ms) in timing.pourMs.indexed)
          TimesRow(
            label: '${i + 1}',
            time: _time(ms),
            split: split(SegmentEnd.pour, ms),
          ),
      ],
      total: total == null
          ? null
          : TimesRow(
              label: l10n.brewTotalTime,
              time: _time(total),
              split: tail == null
                  ? null
                  : l10n.brewSplitAfterLast(_time(tail.endMs - tail.startMs)),
              emphasized: true,
            ),
    ),
  );
}
