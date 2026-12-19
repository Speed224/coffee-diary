import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/equipment/method_icon.dart';
import '../../../core/equipment/method_icon_view.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/charts/chart_style.dart';
import '../../../core/ui/theme.dart';
import '../../../core/ui/tokens.dart';
import 'share_card.dart';

/// What the year card shows: plain, already formatted values. A null value (or
/// an empty list) is left out of the card; nothing is invented.
///
/// NOTE for the year review model (`year_review.dart`): map `YearReview` to this
/// object in the screen; numbers that depend on the locale (kg, scores, money)
/// are formatted by the caller.
class YearCardData {
  /// Creates the card input.
  const YearCardData({
    required this.year,
    required this.brews,
    this.mass,
    this.topCoffee,
    this.coffees = 0,
    this.origins = 0,
    this.roasters = 0,
    this.average,
    this.bestCoffee,
    this.bestScore,
    this.topMethod,
    this.topMethodIcon,
    this.topMethodPercent,
    this.countries = const [],
    this.spend,
    this.perCup,
    this.months = const [],
  });

  /// Calendar year.
  final int year;

  /// Brews made in the year.
  final int brews;

  /// Coffee used, formatted with its unit ("850 g", "1.2 kg").
  final String? mass;

  /// The most brewed coffee; left out when null.
  final String? topCoffee;

  /// Different coffees brewed (0: left out).
  final int coffees;

  /// Origin countries (0: left out).
  final int origins;

  /// Roasters (0: left out).
  final int roasters;

  /// Average score, formatted.
  final String? average;

  /// Best rated coffee, with its [bestScore] (formatted); both or neither.
  final String? bestCoffee;

  /// Average score of [bestCoffee], formatted.
  final String? bestScore;

  /// Most used method name, its icon and its share of the brews in percent.
  final String? topMethod;

  /// Icon of [topMethod].
  final MethodIconValue? topMethodIcon;

  /// Share of the brews made with [topMethod], 0 to 100.
  final int? topMethodPercent;

  /// Origin country names, most brewed first.
  final List<String> countries;

  /// Money spent on bags, formatted like the Stats cost card (no currency symbol); needs [perCup] too.
  final String? spend;

  /// Cost per cup, formatted like the Stats cost card (no currency symbol).
  final String? perCup;

  /// Brews per month, January first; empty or all zero hides the strip.
  final List<int> months;
}

/// Origin countries named on the card before "+N".
const int yearCardMaxCountries = 3;

/// The "My 2026 in coffee" image card (ADR-0030, BT29).
///
/// Same box, theme (Carta light or dark), rounded transparent corners and no
/// text scaling as [ShareCard].
class YearCard extends StatelessWidget {
  /// Creates the card for [data] in [brightness].
  const YearCard({required this.data, required this.brightness, super.key});

  /// What the card shows.
  final YearCardData data;

  /// Light or dark card.
  final Brightness brightness;

  /// The card's own background, for the capture check.
  static Color backgroundOf(Brightness brightness) =>
      AppTheme.of(brightness).colorScheme.surface;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(brightness);
    return Theme(
      data: theme,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: shareCardSize,
          child: Material(
            color: theme.colorScheme.surface,
            shape: theme.cardTheme.shape,
            clipBehavior: Clip.antiAlias,
            child: Builder(builder: (context) => _content(context)),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final tiles = <(String, String)>[
      (data.brews.toString(), l10n.yearCardBrews(data.brews)),
      if (data.coffees > 0)
        (data.coffees.toString(), l10n.yearCardCoffees(data.coffees)),
      if (data.origins > 0)
        (data.origins.toString(), l10n.yearCardCountries(data.origins)),
      if (data.roasters > 0)
        (data.roasters.toString(), l10n.yearCardRoasters(data.roasters)),
      if (data.mass != null) (data.mass!, l10n.yearCardMass),
      if (data.average != null) (data.average!, l10n.yearCardAverageCaption),
    ];
    final shown = data.countries.take(yearCardMaxCountries).toList();
    final more = data.countries.length - shown.length;
    final countries = shown.isEmpty
        ? null
        : more > 0
        ? l10n.yearCardMore(shown.join(', '), more)
        : shown.join(', ');
    final best = data.bestCoffee != null && data.bestScore != null
        ? l10n.yearCardBestCoffeeValue(data.bestCoffee!, data.bestScore!)
        : null;
    final method = data.topMethod == null
        ? null
        : data.topMethodPercent == null
        ? data.topMethod!
        : l10n.yearCardTopMethodValue(data.topMethod!, data.topMethodPercent!);
    final spend = data.spend != null && data.perCup != null
        ? l10n.yearCardSpend(data.spend!, data.perCup!)
        : null;
    final summary = [
      l10n.yearCardHeading('${data.year}'),
      for (final (value, caption) in tiles) '$value $caption',
      ?data.topCoffee == null
          ? null
          : '${l10n.yearCardTopCoffee}: ${data.topCoffee}',
      ?best == null ? null : '${l10n.yearCardBestCoffee}: $best',
      ?method == null ? null : '${l10n.yearCardTopMethod}: $method',
      ?countries,
      ?spend,
    ].join('. ');
    final hasMonths = data.months.any((m) => m > 0);
    return Semantics(
      container: true,
      label: l10n.yearCardSemantics(summary),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Spacing.s,
            children: [
              Text(
                l10n.yearCardHeading('${data.year}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (var i = 0; i < tiles.length; i += 3)
                Row(
                  spacing: Spacing.s,
                  children: [
                    for (var j = i; j < i + 3; j++)
                      Expanded(
                        child: j < tiles.length
                            ? _Tile(value: tiles[j].$1, caption: tiles[j].$2)
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              if (data.topCoffee != null)
                _Line(caption: l10n.yearCardTopCoffee, value: data.topCoffee!),
              if (best != null)
                _Line(caption: l10n.yearCardBestCoffee, value: best),
              if (method != null)
                _Line(
                  caption: l10n.yearCardTopMethod,
                  value: method,
                  icon: data.topMethodIcon,
                ),
              if (countries != null) _Line(caption: null, value: countries),
              if (spend != null)
                Text(
                  spend,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(color: scheme.primary),
                ),
              const Spacer(),
              if (hasMonths) _MonthStrip(months: data.months),
              const ShareCardFooter(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.caption});

  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.s),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.field),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.caption, required this.value, this.icon});

  final String? caption;
  final String value;
  final MethodIconValue? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      spacing: Spacing.xs,
      children: [
        if (icon != null)
          MethodIconView(icon!, size: 18, color: scheme.secondary),
        if (caption != null)
          Text(
            caption!,
            maxLines: 1,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: caption == null ? TextAlign.start : TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Twelve bars, one per month; the busiest one is highlighted.
class _MonthStrip extends StatelessWidget {
  const _MonthStrip({required this.months});

  final List<int> months;

  static const double _barMax = 36;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final letters = DateFormat.MMM(locale).dateSymbols.NARROWMONTHS;
    final top = months.reduce((a, b) => a > b ? a : b);
    final busiest = months.indexOf(top);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: Spacing.xs,
      children: [
        for (var i = 0; i < 12; i++)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Container(
                  height: i < months.length && months[i] > 0
                      ? 4 + (_barMax - 4) * months[i] / top
                      : 2,
                  decoration: BoxDecoration(
                    color: i == busiest ? style.barSelected : style.bar,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(letters[i], style: style.label),
              ],
            ),
          ),
      ],
    );
  }
}
