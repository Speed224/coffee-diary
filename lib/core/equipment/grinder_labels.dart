import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'grind_scale.dart';

/// The icon used for grinders everywhere.
const IconData grinderIcon = Icons.grain_outlined;

/// Sorts [grinders] by lower-cased name.
List<Grinder> sortGrinders(List<Grinder> grinders) =>
    [...grinders]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

/// `0–40 clicks · 600–1,200 rpm` for the scales [g] has, else null.
String? grinderScaleSummary(AppLocalizations l10n, Grinder g) {
  final clicks = g.clickScale;
  final rpmMin = g.rpmMin, rpmMax = g.rpmMax;
  final parts = [
    if (clicks != null) l10n.grinderClickRange(clicks.min, clicks.max),
    if (rpmMin != null && rpmMax != null) l10n.grinderRpmRange(rpmMin, rpmMax),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
