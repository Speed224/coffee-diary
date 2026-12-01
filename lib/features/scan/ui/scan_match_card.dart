import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_repository.dart';
import '../data/coffee_match.dart';

/// What the matcher needs of a saved coffee.
KnownCoffee knownCoffee(CoffeeView v) {
  Set<String> ids(CatalogKind kind) => {
    for (final i in v.items[kind] ?? const <CatalogItem>[]) i.id,
  };
  return KnownCoffee(
    id: v.coffee.id,
    name: v.coffee.name,
    roaster: v.coffee.roaster,
    originIds: ids(CatalogKind.origin),
    varietyIds: ids(CatalogKind.variety),
    hasPhoto: v.coffee.photoPath != null,
  );
}

/// "You already have … Add a bag?": one sure match, or a short list to pick
/// from (nothing picked until the user taps one). "It's a different coffee"
/// hides it.
class ScanMatchCard extends ConsumerStatefulWidget {
  /// Shows [matches] (best first, at least one).
  const ScanMatchCard({
    required this.matches,
    required this.onAddBag,
    super.key,
  });

  /// The likely coffees, best first.
  final List<CoffeeMatch> matches;

  /// Adds a bag to [coffee]; [usePhoto] gives it the photo (it had none).
  final void Function(KnownCoffee coffee, {required bool usePhoto}) onAddBag;

  @override
  ConsumerState<ScanMatchCard> createState() => _ScanMatchCardState();
}

class _ScanMatchCardState extends ConsumerState<ScanMatchCard> {
  String? _picked;
  bool _usePhoto = false;
  bool _hidden = false;

  List<CoffeeMatch> get _matches => widget.matches;

  String _title(AppLocalizations l10n) {
    if (_matches.length > 1) return l10n.scanMatchSeveral;
    final c = _matches.single.coffee;
    final roaster = c.roaster;
    return roaster == null
        ? l10n.scanMatchOneNoRoaster(c.name)
        : l10n.scanMatchOne(c.name, roaster);
  }

  /// Add bag on the hand's side, "different" beside it; stacked when narrow.
  Widget _actions(AppLocalizations l10n, KnownCoffee? chosen) {
    final hand = ref.watch(handednessProvider);
    final add = FilledButton(
      onPressed: chosen == null
          ? null
          : () => widget.onAddBag(
              chosen,
              usePhoto: _usePhoto && !chosen.hasPhoto,
            ),
      child: Text(l10n.scanAddBag),
    );
    final different = TextButton(
      onPressed: () => setState(() => _hidden = true),
      child: Text(l10n.scanDifferentCoffee),
    );
    // Physical sides: left-handed lays the row out right-to-left, so Add bag
    // (last) sits at the left edge; stacked, it is at the bottom.
    final center = hand == Handedness.center;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.s),
      child: OverflowBar(
        spacing: Spacing.s,
        overflowSpacing: Spacing.s,
        textDirection: hand == Handedness.left
            ? TextDirection.rtl
            : TextDirection.ltr,
        alignment: center ? MainAxisAlignment.center : MainAxisAlignment.end,
        overflowAlignment: center
            ? OverflowBarAlignment.center
            : OverflowBarAlignment.end,
        children: [different, add],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final picked = _matches.length == 1 ? _matches.single.coffee.id : _picked;
    final chosen = _matches
        .where((m) => m.coffee.id == picked)
        .firstOrNull
        ?.coffee;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.m),
      child: Card(
        color: theme.colorScheme.secondaryContainer,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.only(
            left: Spacing.m,
            right: Spacing.m,
            top: Spacing.m,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Spacing.s,
            children: [
              Text(
                _title(l10n),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
              if (_matches.length > 1)
                ChipsField<CoffeeMatch>(
                  label: l10n.fieldName,
                  options: _matches,
                  selected: {
                    for (final m in _matches)
                      if (m.coffee.id == picked) m,
                  },
                  onChanged: (s) =>
                      setState(() => _picked = s.firstOrNull?.coffee.id),
                  labelOf: (m) =>
                      [m.coffee.name, ?m.coffee.roaster].join(' · '),
                  allowNone: true,
                ),
              if (chosen != null && !chosen.hasPhoto)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.scanUsePhoto),
                  value: _usePhoto,
                  onChanged: (on) => setState(() => _usePhoto = on),
                ),
              _actions(l10n, chosen),
            ],
          ),
        ),
      ),
    );
  }
}
