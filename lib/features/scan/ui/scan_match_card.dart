import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_repository.dart';
import '../data/coffee_match.dart';
import '../data/water_match.dart';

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

/// What the matcher needs of a saved water.
KnownWater knownWater(Water w) =>
    KnownWater(id: w.id, name: w.name, brand: w.brand);

/// "You already have …": one sure match, or a short list to pick from
/// (nothing picked until the user taps one). The accept action (Add bag,
/// Update this water) sits on the hand's side; the dismiss action ("It's a
/// different coffee / water") hides the card. One card for coffees and
/// waters (ADR-0046).
class ScanMatchCard<T> extends StatefulWidget {
  /// Shows [matches] (best first, at least one).
  const ScanMatchCard({
    required this.matches,
    required this.idOf,
    required this.title,
    required this.pickLabel,
    required this.labelOf,
    required this.acceptIcon,
    required this.acceptLabel,
    required this.dismissLabel,
    required this.onAccept,
    this.acceptShowsLabel = false,
    this.offersPhoto,
    super.key,
  });

  /// The likely matches, best first.
  final List<T> matches;

  /// Identity of a match.
  final String Function(T match) idOf;

  /// The title: of the one match, or of several (null).
  final String Function(T? single) title;

  /// Label of the chips when there are several matches.
  final String pickLabel;

  /// Chip text of a match.
  final String Function(T match) labelOf;

  /// Icon of the accept action.
  final IconData acceptIcon;

  /// Label of the accept action: its tooltip, or its text when
  /// [acceptShowsLabel].
  final String acceptLabel;

  /// Whether the accept action shows its text, a tonal button with
  /// [acceptIcon]: only Add and Save are icon-only (owner, round 6).
  final bool acceptShowsLabel;

  /// Label of the action that hides the card.
  final String dismissLabel;

  /// Whether [match] can take this photo (the "use this photo" switch);
  /// null offers it for none.
  final bool Function(T match)? offersPhoto;

  /// Accepts [match]; [usePhoto] when the switch is on.
  final void Function(T match, {required bool usePhoto}) onAccept;

  @override
  State<ScanMatchCard<T>> createState() => _ScanMatchCardState<T>();
}

class _ScanMatchCardState<T> extends State<ScanMatchCard<T>> {
  String? _picked;
  bool _usePhoto = false;
  bool _hidden = false;

  List<T> get _matches => widget.matches;

  /// Accept on the hand's side, dismiss beside it; stacked when narrow.
  Widget _actions(bool photo, T? chosen) {
    final onAccept = chosen == null
        ? null
        : () => widget.onAccept(chosen, usePhoto: photo && _usePhoto);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.s),
      child: HandedButtonBar(
        primary: widget.acceptShowsLabel
            ? FilledButton.tonalIcon(
                onPressed: onAccept,
                icon: Icon(widget.acceptIcon),
                label: Text(widget.acceptLabel),
              )
            : IconActionButton(
                icon: widget.acceptIcon,
                label: widget.acceptLabel,
                onPressed: onAccept,
              ),
        secondary: TextButton(
          onPressed: () => setState(() => _hidden = true),
          child: Text(widget.dismissLabel),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final single = _matches.length == 1 ? _matches.single : null;
    final picked = single == null ? _picked : widget.idOf(single);
    final chosen = _matches.where((m) => widget.idOf(m) == picked).firstOrNull;
    final photo = chosen != null && (widget.offersPhoto?.call(chosen) ?? false);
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
                widget.title(single),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
              if (single == null)
                ChipsField<T>(
                  label: widget.pickLabel,
                  options: _matches,
                  selected: {?chosen},
                  onChanged: (s) => setState(
                    () => _picked = switch (s.firstOrNull) {
                      final m? => widget.idOf(m),
                      null => null,
                    },
                  ),
                  labelOf: widget.labelOf,
                  allowNone: true,
                ),
              if (photo)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.scanUsePhoto),
                  value: _usePhoto,
                  onChanged: (on) => setState(() => _usePhoto = on),
                ),
              _actions(photo, chosen),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card for the coffees a bag label probably is: "Add bag".
ScanMatchCard<CoffeeMatch> coffeeMatchCard(
  AppLocalizations l10n, {
  required List<CoffeeMatch> matches,
  required void Function(KnownCoffee coffee, {required bool usePhoto}) onAddBag,
}) => ScanMatchCard<CoffeeMatch>(
  matches: matches,
  idOf: (m) => m.coffee.id,
  title: (m) => switch (m?.coffee) {
    null => l10n.scanMatchSeveral,
    KnownCoffee(:final name, roaster: null) => l10n.scanMatchOneNoRoaster(name),
    KnownCoffee(:final name, :final roaster?) => l10n.scanMatchOne(
      name,
      roaster,
    ),
  },
  pickLabel: l10n.fieldName,
  labelOf: (m) => [m.coffee.name, ?m.coffee.roaster].join(' · '),
  acceptIcon: addIcon,
  acceptLabel: l10n.scanAddBag,
  dismissLabel: l10n.scanDifferentCoffee,
  offersPhoto: (m) => !m.coffee.hasPhoto,
  onAccept: (m, {required usePhoto}) => onAddBag(m.coffee, usePhoto: usePhoto),
);

/// The card for the waters a label probably is: "Update this water".
ScanMatchCard<WaterMatch> waterMatchCard(
  AppLocalizations l10n, {
  required List<WaterMatch> matches,
  required void Function(KnownWater water) onUpdate,
}) => ScanMatchCard<WaterMatch>(
  matches: matches,
  idOf: (m) => m.water.id,
  title: (m) => m == null
      ? l10n.scanWaterMatchSeveral
      : l10n.scanWaterMatchOne(m.water.name),
  pickLabel: l10n.fieldName,
  labelOf: (m) => [m.water.name, ?m.water.brand].join(' · '),
  acceptIcon: Icons.edit_outlined,
  acceptLabel: l10n.scanUpdateWater,
  acceptShowsLabel: true,
  dismissLabel: l10n.scanDifferentWater,
  onAccept: (m, {required usePhoto}) => onUpdate(m.water),
);
