import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/brew/brew_labels.dart';
import '../../../../core/brew/brews_repository.dart';
import '../../../../core/brew/cup_taste.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/equipment/brew_method_config.dart';
import '../../../../core/equipment/method_icon_view.dart';
import '../../../../core/equipment/method_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/charts/bar_chart.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/help_hint.dart';
import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/safe_bottom.dart';
import '../../../../core/ui/section_header.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../../data/suggestions_providers.dart';
import '../widgets/quick_taste_sheet.dart';
import 'suggestion_card.dart';
import 'suggestions_help.dart';
import 'trial_list.dart';

/// The dial-in page of one coffee set on one method (R22): the suggestion for
/// the next brew, the recent times against the target band and the trials.
class SuggestionsScreen extends ConsumerStatefulWidget {
  /// Creates the page for [coffeeIds] and, optionally, [methodId].
  const SuggestionsScreen({required this.coffeeIds, this.methodId, super.key});

  /// The coffees of the set (one, or a blend).
  final Set<String> coffeeIds;

  /// The method to read; null picks the one with suggestions.
  final String? methodId;

  @override
  ConsumerState<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends ConsumerState<SuggestionsScreen> {
  late String? _methodId = widget.methodId;
  // "How was it?" opens by itself once per visit (DI20).
  bool _asked = false;
  int? _selected;

  void _askTaste(BrewEntry newest) {
    if (_asked) return;
    _asked = true;
    if (newest.rating != null ||
        parseCupTaste(newest.brew.quickTaste) != null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showQuickTasteSheet(context, ref, brewId: newest.brew.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final key = suggestionKey(widget.coffeeIds, _methodId);
    final page = ref.watch(suggestionPageProvider(key));
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.suggestTitle),
        actions: [
          HelpButton(
            tooltip: l10n.suggestHelpTooltip,
            onPressed: () => showSafeSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => const SuggestionsHelp(),
            ),
          ),
        ],
      ),
      body: page.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            EmptyState(icon: Icons.error_outline, title: l10n.commonLoadError),
        data: (p) {
          if (p.method == null) {
            return EmptyState(
              icon: suggestIcon,
              title: l10n.suggestEmptyTitle,
              message: l10n.suggestEmptyMessage,
            );
          }
          if (p.suggestion != null) _askTaste(p.trials.last);
          return _body(context, p);
        },
      ),
    );
  }

  Widget _body(BuildContext context, SuggestionPage p) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final method = p.method!;
    final newest = p.trials.last;
    final suggestion = p.suggestion;
    final ctx = p.context;
    final roast = ctx?.roastKey;
    final timed = [
      for (final e in p.trials)
        if (e.brew.totalTimeMs != null) e,
    ];
    final shown = timed.length > 8 ? timed.sublist(timed.length - 8) : timed;
    final selected = (_selected ?? shown.length - 1).clamp(
      0,
      shown.isEmpty ? 0 : shown.length - 1,
    );
    String clock(double seconds) =>
        formatBrewDuration(Duration(seconds: seconds.round()));
    final target = p.target;
    String range() => target == null
        ? ''
        : '${clock(target.band.min.toDouble())}–'
              '${clock(target.band.max.toDouble())}';
    return ListView(
      padding: const EdgeInsets.all(Spacing.m),
      children: [
        Text(
          brewTitle(l10n, newest),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: Spacing.s),
        if (p.methods.length > 1)
          Wrap(
            spacing: Spacing.s,
            children: [
              for (final m in p.methods)
                ChoiceChip(
                  avatar: MethodIconView(m.methodIcon),
                  label: Text(methodLabel(l10n, m)),
                  selected: m.id == method.id,
                  onSelected: (_) => setState(() {
                    _methodId = m.id;
                    _selected = null;
                  }),
                ),
            ],
          )
        else
          Row(
            spacing: Spacing.s,
            children: [
              MethodIconView(method.methodIcon),
              Text(methodLabel(l10n, method)),
            ],
          ),
        const SizedBox(height: Spacing.m),
        if (suggestion != null && ctx != null)
          SuggestionCard(
            suggestion: suggestion,
            scale: ctx.grinder,
            basis: ctx.ratioBasis,
            roastLabel: roast == null
                ? null
                : catalogBuiltInLabel(l10n, CatalogKind.roastLevel, roast),
            onBrewAgain: () =>
                context.push(AppRoutes.brewSuggested(suggestion.brewId)),
            onTaste: newest.rating == null
                ? () => showQuickTasteSheet(
                    context,
                    ref,
                    brewId: newest.brew.id,
                    current: parseCupTaste(newest.brew.quickTaste),
                  )
                : null,
          )
        else ...[
          Column(
            spacing: Spacing.s,
            children: [
              const Icon(suggestIcon, size: Sizes.emptyStateIcon),
              Text(
                l10n.suggestNoStyleTitle(methodLabel(l10n, method)),
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              Text(
                l10n.suggestNoStyleMessage(methodLabel(l10n, method)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          HandedAlign(
            child: TextButton(
              onPressed: () => context.push(AppRoutes.methodEdit(method.id)),
              child: Text(l10n.suggestOpenMethod),
            ),
          ),
        ],
        if (shown.length >= 2 && target != null) ...[
          SectionHeader(l10n.suggestTimesTitle(ctx?.style.name ?? '')),
          BarChart(
            values: [for (final e in shown) e.brew.totalTimeMs! / 1000],
            axisLabels: [
              for (final e in shown)
                DateFormat.Md(locale).format(e.brew.brewedAt.toLocal()),
            ],
            semanticLabels: [
              for (final e in shown)
                '${DateFormat.Md(locale).format(e.brew.brewedAt.toLocal())}, '
                    '${clock(e.brew.totalTimeMs! / 1000)}',
            ],
            selected: selected,
            onSelect: (i) => setState(() => _selected = i),
            formatValue: clock,
            band: (
              min: target.band.min.toDouble(),
              max: target.band.max.toDouble(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.s),
            child: Text(
              target.personal
                  ? l10n.suggestBandPersonal(range())
                  : l10n.suggestBandGeneric(range()),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
        TrialList(
          trials: p.trials,
          onOpen: (id) => context.push(AppRoutes.brew(id)),
        ),
      ],
    );
  }
}
