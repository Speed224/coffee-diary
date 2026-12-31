import 'package:intl/intl.dart';

import '../equipment/brew_field.dart';
import '../equipment/brew_values.dart';
import '../equipment/brew_values_format.dart';
import '../equipment/method_labels.dart';
import '../l10n/l10n.dart';
import '../utils/durations.dart';
import '../utils/numbers.dart';
import 'brew_timing.dart';
import 'brews_repository.dart';
import 'extraction.dart';

/// Heading of a diary day: Today, Yesterday, else the date.
///
/// [local] is a local date-time; [now] defaults to the current time.
String diaryDayLabel(
  AppLocalizations l10n,
  String locale,
  DateTime local, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  // UTC dates make the day difference immune to daylight-saving shifts.
  final today = DateTime.utc(current.year, current.month, current.day);
  final day = DateTime.utc(local.year, local.month, local.day);
  return switch (today.difference(day).inDays) {
    0 => l10n.diaryToday,
    1 => l10n.diaryYesterday,
    _ => DateFormat.yMMMEd(locale).format(local),
  };
}

/// The ratio of a brew on its method's basis, or null when not computable.
double? brewEntryRatio(BrewEntry e) => brewRatio(
  e.brew.values,
  effectiveRatioBasis(e.method.fields, e.method.ratioBasis),
);

/// The extraction yield of a brew in percent (ADR-0058), or null when the TDS,
/// the coffee in cup or the dose is missing.
double? brewEntryExtraction(BrewEntry e) => extractionYield(
  tds: e.brew.tdsPercent,
  beverage: e.brew.values.beverageGrams,
  dose: e.brew.values.doseGrams,
);

/// A TDS in percent, up to two decimals, in [locale] (no unit).
String formatTds(String locale, double tds) =>
    NumberFormat('0.##', locale).format(tds);

/// An extraction yield in percent with one decimal, in [locale] (no unit).
String formatExtraction(String locale, double ey) =>
    formatOneDecimal(locale, ey);

/// `1.35 %` for the TDS [tds] (detail tile, compare table).
String brewTdsText(AppLocalizations l10n, String locale, double tds) =>
    l10n.unitPercent(formatTds(locale, tds));

/// `20.1 % · ideal 18–22 %` for the extraction yield [ey] (form helper and
/// detail tile).
String brewExtractionText(AppLocalizations l10n, String locale, double ey) =>
    l10n.brewExtractionValue(
      formatExtraction(locale, ey),
      idealExtraction.min.round().toString(),
      idealExtraction.max.round().toString(),
    );

/// Title of a brew row: the coffee names in order joined with ` + ` (BL19),
/// or the method when there is no bag.
String brewTitle(AppLocalizations l10n, BrewEntry e) => e.parts.isEmpty
    ? methodLabel(l10n, e.method)
    : e.parts.map((p) => p.coffee.name).join(' + ');

/// The coffees of a brew with their grams: `Ethiopia 10 g + Brazil 5 g`
/// (compare); empty without a bag.
String brewCoffeesText(AppLocalizations l10n, BrewEntry e) => e.parts
    .map((p) => '${p.coffee.name} ${l10n.unitGramsDecimal(p.grams)}')
    .join(' + ');

/// Subtitle of a brew row: method (when the title is the coffee), dose (the
/// parts `10 g + 5 g` for a blend), ratio, extraction yield (when the TDS is
/// known), total time and the water name, joined with ` · `.
String brewSubtitle(AppLocalizations l10n, String locale, BrewEntry e) {
  final ratio = brewEntryRatio(e);
  final total = e.brew.totalTimeMs;
  final ey = brewEntryExtraction(e);
  return [
    if (e.parts.isNotEmpty) methodLabel(l10n, e.method),
    if (e.isBlend)
      e.parts.map((p) => l10n.unitGramsDecimal(p.grams)).join(' + ')
    else
      l10n.unitGramsDecimal(e.brew.doseGrams),
    if (ratio != null) brewRatioText(l10n, ratio),
    if (ey != null) l10n.brewExtractionShort(formatExtraction(locale, ey)),
    if (total != null) formatBrewDuration(Duration(milliseconds: total)),
    ?e.water?.name,
  ].join(' · ');
}
