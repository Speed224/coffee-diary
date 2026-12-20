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
    final method = p.method!;
    final newest = p.trials.last;
    final suggestion = p.suggestion;
    final ctx = p.context;
    final roast = ctx?.roastKey;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Spacing.m,
        Spacing.m,
        Spacing.m,
        Spacing.m + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        ..._header(context, p),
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
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.4,
            child: EmptyState(
              icon: suggestIcon,
              title: l10n.suggestNoStyleTitle(methodLabel(l10n, method)),
              message: l10n.suggestNoStyleMessage(methodLabel(l10n, method)),
            ),
          ),
          HandedAlign(
            child: TextButton(
              onPressed: () => context.push(AppRoutes.methodEdit(method.id)),
              child: Text(l10n.suggestOpenMethod),
            ),
          ),
        ],
        ..._chart(context, p),
        TrialList(
          trials: p.trials,
          onOpen: (id) => context.push(AppRoutes.brew(id)),
        ),
      ],
    );
  }

  /// The set's title and the method (chips with two or more methods).
  List<Widget> _header(BuildContext context, SuggestionPage p) {
    final l10n = context.l10n;
    final method = p.method!;
    return [
      Text(
        brewTitle(l10n, p.trials.last),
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
    ];
  }

  /// The last 8 timed trials against the target band; hidden with fewer than
  /// two.
  List<Widget> _chart(BuildContext context, SuggestionPage p) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final target = p.target;
    final timed = [
      for (final e in p.trials)
        if (e.brew.totalTimeMs != null) e,
    ];
    final shown = timed.length > 8 ? timed.sublist(timed.length - 8) : timed;
    if (shown.length < 2 || target == null) return const [];
    final selected = (_selected ?? shown.length - 1).clamp(0, shown.length - 1);
    String clock(double seconds) =>
        formatBrewDuration(Duration(seconds: seconds.round()));
    String day(BrewEntry e) =>
        DateFormat.Md(locale).format(e.brew.brewedAt.toLocal());
    final range =
        '${clock(target.band.min.toDouble())}–'
        '${clock(target.band.max.toDouble())}';
    return [
      SectionHeader(l10n.suggestTimesTitle(p.context?.style.name ?? '')),
      BarChart(
        values: [for (final e in shown) e.brew.totalTimeMs! / 1000],
        axisLabels: [for (final e in shown) day(e)],
        semanticLabels: [
          for (final e in shown)
            '${day(e)}, ${clock(e.brew.totalTimeMs! / 1000)}',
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
              ? l10n.suggestBandPersonal(range)
              : l10n.suggestBandGeneric(range),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }
}
