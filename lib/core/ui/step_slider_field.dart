import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../equipment/grind_scale.dart';
import '../l10n/l10n.dart';
import 'first_tap_ends_editing.dart';
import 'tokens.dart';

/// A slider over a [GrindScale] with value readout, minus / plus and clear.
///
/// Layout: label left, value right (`–` when null) and a clear button while a
/// value is set, then `[−] slider [+]` (48 dp buttons). Every change is snapped
/// to the scale and followed by a selection click. A null value shows the
/// thumb in the middle in a muted color; the first drag, tap or ± sets a value
/// (± from null sets the middle position). It is not a text field: no keyboard.
/// A press that only ends the editing ([FirstTapEndsEditing]) does not move it.
///
/// It takes a [GrindScale] because that is its only use today; a generic
/// numeric slider would be extracted on a second use.
class StepSliderField extends StatelessWidget {
  /// Creates the field.
  const StepSliderField({
    required this.label,
    required this.value,
    required this.scale,
    required this.format,
    required this.onChanged,
    this.semanticsLabel,
    this.clearable = true,
    this.enabled = true,
    super.key,
  });

  /// Field label.
  final String label;

  /// Current position, or null when not set.
  final double? value;

  /// Positions the slider offers.
  final GrindScale scale;

  /// Text for a position, e.g. `24.5 clicks`.
  final String Function(double) format;

  /// Called with a snapped value, or null when cleared.
  final ValueChanged<double?> onChanged;

  /// Screen-reader name of the slider (defaults to [label]).
  final String? semanticsLabel;

  /// Whether the clear button shows (false for a setting that always has a
  /// value).
  final bool clearable;

  /// False greys the field out and ignores input.
  final bool enabled;

  /// Above this many steps the drag is continuous and snapped on change.
  static const int _maxDivisions = 500;

  static const _touch = BoxConstraints(
    minWidth: Sizes.minTouch,
    minHeight: Sizes.minTouch,
  );

  double get _middle => scale.snap((scale.min + scale.max) / 2);

  void _set(double next) {
    final snapped = scale.snap(next);
    if (snapped == value) return;
    HapticFeedback.selectionClick();
    onChanged(snapped);
  }

  void _nudge(int direction) {
    final current = value;
    _set(current == null ? _middle : current + direction * scale.step);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = value;
    final unset = current == null;
    final shown = current ?? _middle;
    final text = unset ? '–' : format(current);
    final muted = scheme.outlineVariant;
    final steps = scale.steps;
    return Semantics(
      container: true,
      label: semanticsLabel ?? label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.minTouch),
            child: Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (!unset && clearable)
                  IconButton(
                    tooltip: l10n.commonClear,
                    constraints: _touch,
                    icon: const Icon(Icons.close),
                    onPressed: () => onChanged(null),
                  )
                else
                  const SizedBox(width: Spacing.s),
              ],
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: l10n.commonDecrease,
                constraints: _touch,
                icon: const Icon(Icons.remove),
                onPressed: !enabled || (!unset && current <= scale.min)
                    ? null
                    : () => _nudge(-1),
              ),
              Expanded(
                child: SliderTheme(
                  data: unset
                      ? SliderTheme.of(context).copyWith(
                          thumbColor: muted,
                          activeTrackColor: muted,
                          inactiveTrackColor: muted,
                          activeTickMarkColor: Colors.transparent,
                          inactiveTickMarkColor: Colors.transparent,
                          overlayColor: muted.withValues(alpha: 0.2),
                        )
                      : SliderTheme.of(context),
                  child: Slider(
                    value: shown.clamp(scale.min, scale.max),
                    min: scale.min,
                    max: scale.max,
                    divisions: steps > _maxDivisions || steps < 1
                        ? null
                        : steps,
                    semanticFormatterCallback: (v) =>
                        unset ? '–' : format(scale.snap(v)),
                    // Slider moves on tap-down, before the arena is decided:
                    // a press that only ends the editing must not move it.
                    onChanged: !enabled
                        ? null
                        : (next) {
                            if (FirstTapEndsEditing.endingEditing(context)) {
                              return;
                            }
                            _set(next);
                          },
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.commonIncrease,
                constraints: _touch,
                icon: const Icon(Icons.add),
                onPressed: !enabled || (!unset && current >= scale.max)
                    ? null
                    : () => _nudge(1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
