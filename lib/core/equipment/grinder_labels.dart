import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'grind_scale.dart';
import 'grinder_burrs.dart';

/// The icon used for grinders everywhere.
const IconData grinderIcon = Icons.grain_outlined;

/// The localized name of the burr type [stored] (null for none or a name
/// this app does not know).
String? grinderBurrTypeText(AppLocalizations l10n, String? stored) {
  final type = burrTypeOf(stored);
  return type == null ? null : l10n.grinderBurrTypeName(type.name);
}

/// `Flat · 64 mm · 0–40 clicks · 600–1,200 rpm` for what [g] has (burr type,
/// burr size, click range, rpm range), else null. The one summary line of a
/// grinder (list and pickers).
String? grinderSummary(AppLocalizations l10n, Grinder g) {
  final clicks = g.clickScale;
  final rpmMin = g.rpmMin, rpmMax = g.rpmMax;
  final type = grinderBurrTypeText(l10n, g.burrType);
  final size = g.burrSizeMm;
  final parts = [
    ?type,
    if (size != null) l10n.unitMillimetres(size),
    if (clicks != null) l10n.grinderClickRange(clicks.min, clicks.max),
    if (rpmMin != null && rpmMax != null) l10n.grinderRpmRange(rpmMin, rpmMax),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
