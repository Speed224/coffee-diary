import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/photo_thumb.dart';
import '../../../core/ui/tokens.dart';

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
            size: 64,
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
