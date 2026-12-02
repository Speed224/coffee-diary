import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/equipment/water_judgement.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/equipment/water_params.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/tokens.dart';

/// Explains the coffee judgement of a water: its measures and levels, the
/// ranges (from [WaterMetric.bands] only), the levels, why and the sources
/// (ADR-0040, spec r5 §4.4).
Future<void> showWaterJudgementSheet(BuildContext context, WaterJudgement j) =>
    showSafeSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => WaterJudgementSheet(judgement: j),
    );

/// The content of [showWaterJudgementSheet].
class WaterJudgementSheet extends StatelessWidget {
  /// Creates the sheet for [judgement].
  const WaterJudgementSheet({required this.judgement, super.key});

  /// The water's judgement.
  final WaterJudgement judgement;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final factor = NumberFormat('0.##', locale).format(tdsMeterFactor);
    Widget p(String s) => Text(s, style: text.bodyMedium);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.s,
        children: [
          Text(l10n.waterJudgeTitle, style: text.titleLarge),
          _ThisWater(judgement),
          p(l10n.waterJudgeIntro),
          _Heading(l10n.waterJudgeRangesTitle),
          for (final m in WaterMetric.values) _Ranges(m),
          _Heading(l10n.waterJudgeLevelsTitle),
          for (final v in [...WaterVerdict.values, null]) _Level(v),
          _Heading(l10n.waterJudgeWhyTitle),
          p(l10n.waterJudgeWhyHardness),
          p(l10n.waterJudgeWhyAlkalinity),
          p(l10n.waterJudgeWhyTds),
          p(l10n.waterJudgeNotUsed),
          p(l10n.waterJudgeAnchors),
          p(l10n.waterJudgeTdsMeter(factor)),
          p(l10n.waterJudgeBottles),
          _Heading(l10n.waterJudgeSourcesTitle),
          Text(
            l10n.waterJudgeSources,
            style: text.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// A section title of the sheet.
class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Spacing.s),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// The verdict chip and one line per measure of this water.
class _ThisWater extends StatelessWidget {
  const _ThisWater(this.j);

  final WaterJudgement j;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final style = Theme.of(context).textTheme.bodyMedium;
    final verdict = j.verdict;
    final levels = j.levels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Spacing.xs,
      children: [
        StatusChip(
          label: waterVerdictLabel(l10n, verdict),
          tone: waterVerdictTone(verdict),
        ),
        for (final MapEntry(key: m, value: v) in j.values.entries)
          Text(
            '${waterMetricLabel(l10n, m)} '
            '${waterMetricValue(l10n, locale, m, v)} · '
            '${waterVerdictLabel(l10n, levels[m])}',
            style: style,
          ),
        if (verdict == null)
          Text(waterVerdictMeaning(l10n, null), style: style),
      ],
    );
  }
}

/// The ranges of one measure, built from its bands.
class _Ranges extends StatelessWidget {
  const _Ranges(this.m);

  final WaterMetric m;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final digits = NumberFormat(
      '0',
      Localizations.localeOf(context).toString(),
    );
    final text = Theme.of(context).textTheme;
    final unit = m.asCaCO3 ? l10n.unitMgPerLCaCO3 : l10n.unitMgPerL;
    Widget row(String range, WaterVerdict level) => Row(
      spacing: Spacing.m,
      children: [
        Expanded(child: Text(range, style: text.bodyMedium)),
        Text(waterVerdictLabel(l10n, level), style: text.bodyMedium),
      ],
    );
    final bands = m.bands;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${waterMetricLabel(l10n, m)} ($unit)', style: text.titleSmall),
        for (final (i, (upTo, level)) in bands.indexed)
          row(
            l10n.waterRange(
              digits.format(i == 0 ? 0 : bands[i - 1].$1 + 1),
              digits.format(upTo),
            ),
            level,
          ),
        row(
          l10n.waterRangeAbove(digits.format(bands.last.$1 + 1)),
          WaterVerdict.notRecommended,
        ),
      ],
    );
  }
}

/// A level and what it means.
class _Level extends StatelessWidget {
  const _Level(this.v);

  final WaterVerdict? v;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(waterVerdictLabel(l10n, v), style: text.titleSmall),
        Text(waterVerdictMeaning(l10n, v), style: text.bodyMedium),
      ],
    );
  }
}
