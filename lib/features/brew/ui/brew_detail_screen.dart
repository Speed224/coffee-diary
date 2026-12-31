import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../app/routes.dart';
import '../../../core/brew/blend.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/brew/cup_taste.dart';
import '../../../core/brew/retention.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/record_actions.dart';
import '../../../core/ui/split_bar.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/durations.dart';
import '../../../core/utils/numbers.dart';
import 'brew_actions.dart';
import 'widgets/quick_taste_sheet.dart';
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
    final entryState = ref.watch(brewEntryProvider(brewId));
    final ratingState = ref.watch(ratingEntryProvider(brewId));
    final entry = entryState.value;
    if (entry == null || !ratingState.hasValue) {
      return WaitingPage(of: [entryState, ratingState]);
    }
    final rating = ratingState.value;
    return FloatingActionScaffold(
      appBar: AppBar(
        title: Text(methodLabel(l10n, entry.method)),
        actions: [
          if (entry.parts.isNotEmpty)
            IconButton(
              icon: const Icon(suggestIcon),
              tooltip: l10n.suggestTitle,
              onPressed: () => context.push(
                AppRoutes.suggestions(
                  coffeeIds: entry.coffeeIds,
                  methodId: entry.method.id,
                ),
              ),
            ),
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
        padding: EdgeInsets.only(
          bottom: FloatingActionScaffold.clearance(context),
        ),
        children: [
          ..._rows(context, entry),
          if (parseCupTaste(entry.brew.quickTaste) case final taste?)
            _tile(
              l10n.quickTasteField,
              l10n.quickTasteLabel(taste.name),
              onTap: () => showQuickTasteSheet(
                context,
                ref,
                brewId: brewId,
                current: taste,
              ),
            ),
          RatingSection(
            rating: rating,
            onEdit: () => context.push(AppRoutes.brewRate(brewId)),
          ),
        ],
      ),
      // Icon-only, named by its tooltip (owner, round 7). Rated brews edit
      // the rating from the icon next to its header.
      action: rating != null
          ? null
          : IconFab(
              icon: rateIcon,
              label: l10n.ratingRate,
              onPressed: () => context.push(AppRoutes.brewRate(brewId)),
            ),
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
  final cost = partsCost([
    for (final p in e.parts)
      (grams: p.grams, price: p.lot.price, weightGrams: p.lot.weightGrams),
  ]);
  final percents = blendPercents([for (final p in e.parts) p.grams]);
  final retained = retainedWater(
    water: brew.waterGrams,
    beverage: brew.beverageGrams,
    dose: brew.doseGrams,
  );
  return [
    ListTile(
      title: Text(
        DateFormat.yMMMEd(locale).add_Hm().format(brew.brewedAt.toLocal()),
      ),
    ),
    if (e.isBlend) ...[
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.m,
          vertical: Spacing.s,
        ),
        child: SplitBar(
          parts: [
            for (final c in blendByCoffee([
              for (final p in e.parts)
                (coffeeId: p.coffee.id, name: p.coffee.name, grams: p.grams),
            ]))
              (label: c.name, value: c.grams),
          ],
        ),
      ),
      for (final (i, p) in e.parts.indexed)
        _tile(
          p.coffee.name,
          l10n.brewBlendPartValue(l10n.unitGramsDecimal(p.grams), percents[i]),
          onTap: () => context.push(AppRoutes.coffee(p.coffee.id)),
        ),
    ] else if (e.parts.firstOrNull?.coffee case final coffee?)
      _tile(
        l10n.brewLotField,
        coffee.name,
        onTap: () => context.push(AppRoutes.coffee(coffee.id)),
      ),
    for (final f in BrewField.values)
      if (brewFieldValueText(l10n, brew.values, f, grinder: e.grinder)
          case final text?)
        _tile(brewFieldLabel(l10n, f), text),
    if (brew.tdsPercent case final tds?)
      _tile(l10n.fieldTds, brewTdsText(l10n, locale, tds)),
    if (brewEntryExtraction(e) case final ey?)
      _tile(l10n.brewExtraction, brewExtractionText(l10n, locale, ey)),
    if (ratio != null)
      ListTile(title: Text(l10n.brewRatioLabel(brewRatioText(l10n, ratio)))),
    if (retained != null)
      ListTile(
        title: Text(
          l10n.brewRetained(
            l10n.unitGramsDecimal(retained.grams),
            formatOneDecimal(locale, retained.perGram),
          ),
        ),
      ),
    if (cost != null) _tile(l10n.brewCostLabel, formatAmount(locale, cost)),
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

String? _joinedOrNull(List<String> parts) =>
    parts.isEmpty ? null : parts.join(' · ');

/// The marks of [timing] in the shared times block: the bloom (with its
/// water and its grams), each pour as an interval with its grams (ADR-0047),
/// its duration and the wait before it, and the total with the drawdown (ADR-0044). Unknown ends show nothing.
Widget _timesBlock(BuildContext context, BrewTiming timing) {
  final l10n = context.l10n;
  final bloom = timing.bloomMs;
  final bloomPour = timing.bloomPourEndMs;
  final total = timing.totalMs;
  final durations = timing.pourDurationsMs;
  final gaps = timing.gapsMs;
  final drawdown = timing.drawdownMs;
  String? pourSplit(int i) {
    final gap = i == 0 ? null : gaps[i - 1];
    final parts = [
      if (timing.pours[i].grams case final g?) l10n.unitGramsDecimal(g),
      if (durations[i] case final d?) l10n.brewSplit(_time(d)),
      if (gap != null && gap > 0) l10n.brewGapAt(_time(gap)),
    ];
    return _joinedOrNull(parts);
  }

  return Padding(
    padding: const EdgeInsets.all(Spacing.m),
    child: TimesBlock(
      bloom: bloom == null
          ? null
          : TimesRow(
              label: l10n.brewBloom,
              time: _time(bloom),
              split: _joinedOrNull([
                if (bloomPour != null)
                  l10n.brewBloomWaterUntil(_time(bloomPour)),
                if (timing.bloomPourGrams case final g?)
                  l10n.unitGramsDecimal(g),
              ]),
              icon: Icons.local_florist_outlined,
              tint: Theme.of(context).colorScheme.tertiary,
            ),
      pours: [
        for (final (i, p) in timing.pours.indexed)
          TimesRow(
            label: '${i + 1}',
            time: formatPourInterval(p),
            split: pourSplit(i),
          ),
      ],
      total: total == null
          ? null
          : TimesRow(
              label: l10n.brewTotalTime,
              time: _time(total),
              split: drawdown == null
                  ? null
                  : l10n.brewDrawdownAt(_time(drawdown)),
              emphasized: true,
            ),
    ),
  );
}
