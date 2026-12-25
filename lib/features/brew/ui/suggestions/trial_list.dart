import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_labels.dart';
import '../../../../core/brew/brew_timing.dart';
import '../../../../core/brew/brews_repository.dart';
import '../../../../core/brew/cup_taste.dart';
import '../../../../core/equipment/brew_values.dart';
import '../../../../core/equipment/brew_values_format.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/capped_list.dart';
import '../../../../core/ui/section_header.dart';
import '../../../../core/ui/status_chip.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';

/// Only the grind value the engine reads: the clicks, else the text.
BrewValues _engineGrind(BrewValues v) => v.grindClicks != null
    ? BrewValues(grindClicks: v.grindClicks)
    : BrewValues(grindSetting: v.grindSetting);

/// The brews of the set on this method, newest first: when, grind, time, ratio
/// and temperature; the score with an up arrow when it beat the previous
/// scored trial, else the quick taste (DI23).
class TrialList extends StatelessWidget {
  /// Creates the list from [trials], oldest first.
  const TrialList({required this.trials, required this.onOpen, super.key});

  /// The brews, oldest first.
  final List<BrewEntry> trials;

  /// Opens the detail of a brew.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final theme = Theme.of(context);
    // Whether each trial beat the previous scored one.
    final up = <String, bool>{};
    int? previous;
    for (final e in trials) {
      final score = e.rating?.overall;
      if (score == null) continue;
      up[e.brew.id] = previous != null && score > previous;
      previous = score;
    }
    final newestFirst = trials.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.suggestTrialsTitle),
        CappedList(
          itemCount: newestFirst.length,
          itemBuilder: (context, i) {
            final e = newestFirst[i];
            final score = e.rating?.overall;
            final taste = parseCupTaste(e.brew.quickTaste);
            final total = e.brew.totalTimeMs;
            final ratio = brewEntryRatio(e);
            final subtitle = [
              ?grindValueText(
                l10n,
                _engineGrind(e.brew.values),
                grinder: e.grinder,
              ),
              if (total != null)
                formatBrewDuration(Duration(milliseconds: total)),
              if (ratio != null) brewRatioText(l10n, ratio),
              if (e.brew.waterTempC case final t?) l10n.unitCelsius(t),
            ].join(' · ');
            return ListTile(
              title: Text(
                DateFormat.MMMd(locale)
                    .add_Hm()
                    .format(e.brew.brewedAt.toLocal()),
              ),
              subtitle: subtitle.isEmpty ? null : Text(subtitle),
              trailing: score != null
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: Spacing.xs,
                      children: [
                        if (up[e.brew.id] ?? false)
                          Semantics(
                            label: l10n.suggestScoreUp,
                            child: Icon(
                              Icons.arrow_upward,
                              size: Sizes.icon * 0.75,
                              color: theme.colorScheme.tertiary,
                            ),
                          ),
                        Text('$score', style: theme.textTheme.titleMedium),
                      ],
                    )
                  : taste == null
                  ? null
                  : StatusChip(
                      label: l10n.quickTasteLabel(taste.name),
                      tone: StatusTone.neutral,
                      compact: true,
                    ),
              onTap: () => onOpen(e.brew.id),
            );
          },
        ),
      ],
    );
  }
}
