import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/stock/altitude.dart';
import '../../../core/stock/altitude_label.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/photo_thumb.dart';
import '../../../core/ui/tokens.dart';
import '../data/scan_models.dart';

/// The photographed sides (tap = full screen) and the "Add another side"
/// button while there is room.
class ScanSidesRow extends StatelessWidget {
  /// Shows [images]; [onAdd] null hides the button.
  const ScanSidesRow({
    required this.images,
    required this.onView,
    required this.onAdd,
    super.key,
  });

  /// Image paths, front first.
  final List<String> images;

  /// Opens image [path] full screen.
  final void Function(String path) onView;

  /// Photographs another side; null when no more can be added.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: Spacing.s,
      runSpacing: Spacing.s,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final path in images)
          PhotoThumb(
            file: File(path),
            semanticLabel: l10n.photoSemantic,
            onTap: () => onView(path),
          ),
        if (onAdd != null)
          OutlinedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(l10n.scanAddSide),
          ),
      ],
    );
  }
}

/// "All text read" (collapsed) with the switch that adds it to the notes.
class ScanAllText extends StatelessWidget {
  /// Shows [lines].
  const ScanAllText({
    required this.lines,
    required this.addToNotes,
    required this.onAddToNotes,
    super.key,
  });

  /// Every line read.
  final List<String> lines;

  /// Whether the text goes into the notes.
  final bool addToNotes;

  /// Called when the switch changes.
  final ValueChanged<bool> onAddToNotes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ExpansionTile(
      title: Text(l10n.scanAllText),
      shape: const Border(),
      collapsedShape: const Border(),
      childrenPadding: EdgeInsets.zero,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SelectableText(lines.join('\n')),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.scanAddToNotes),
          value: addToNotes,
          onChanged: onAddToNotes,
        ),
      ],
    );
  }
}

/// The bag values read (roast date, weight, price) as chips.
class ScanBagRow extends StatelessWidget {
  /// Shows the facts of [bag] that have a value.
  const ScanBagRow({
    required this.bag,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  /// The values read.
  final BagFacts bag;

  /// The facts that go into the bag.
  final Set<BagFact> selected;

  /// Called with the new selection.
  final ValueChanged<Set<BagFact>> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    return ChipsField<BagFact>(
      label: l10n.scanBag,
      options: bag.present.toList(),
      selected: selected,
      onChanged: onChanged,
      labelOf: (f) => switch (f) {
        BagFact.roastDate =>
          '${l10n.fieldRoastDate}: '
              '${DateFormat.yMMMd(locale).format(bag.roastDate!)}',
        BagFact.weight => '${bag.weightGrams} ${l10n.unitGramsSuffix}',
        BagFact.price =>
          '${l10n.fieldPrice}: '
              '${NumberFormat('0.00', locale).format(bag.price)}',
      },
      multiple: true,
    );
  }
}

/// The coffee's altitude read (one chip, ADR-0042).
class ScanAltitudeRow extends StatelessWidget {
  /// Shows [altitude], picked when [selected].
  const ScanAltitudeRow({
    required this.altitude,
    required this.selected,
    required this.onChanged,
    this.replaces = false,
    super.key,
  });

  /// The value read.
  final Altitude altitude;

  /// Whether it goes into the form.
  final bool selected;

  /// Called with the new choice.
  final ValueChanged<bool> onChanged;

  /// Whether the form already has an altitude ("Replaces" hint).
  final bool replaces;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ChipsField<Altitude>(
      label: l10n.fieldAltitude,
      options: [altitude],
      selected: {if (selected) altitude},
      onChanged: (on) => onChanged(on.isNotEmpty),
      labelOf: (a) => altitudeLabel(l10n, a),
      allowNone: true,
      helperText: replaces ? l10n.scanReplaces : null,
    );
  }
}

/// Reading (no [sides]), failed or "nothing found" with the sides above.
class ScanStatus extends StatelessWidget {
  /// Shows the spinner while [sides] is null.
  const ScanStatus({required this.sides, required this.failed, super.key});

  /// The sides row; null while reading.
  final Widget? sides;

  /// Whether the reading failed (else nothing was found).
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final top = sides;
    if (top == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Spacing.m,
          children: [const CircularProgressIndicator(), Text(l10n.scanReading)],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.all(Spacing.m), child: top),
        Expanded(
          // Centred above the floating Continue.
          child: Padding(
            padding: EdgeInsets.only(
              bottom: FloatingActionScaffold.clearance(context),
            ),
            child: failed
                ? EmptyState(
                    icon: Icons.error_outline,
                    title: l10n.scanFailedTitle,
                    message: l10n.scanFailedMessage,
                  )
                : EmptyState(
                    icon: Icons.search_off,
                    title: l10n.scanNothingTitle,
                    message: l10n.scanNothingMessage,
                  ),
          ),
        ),
      ],
    );
  }
}
