import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../rating/rating.dart';
import 'tokens.dart';

/// Ten tappable segments numbered 1-10; the ones up to [value] are filled.
///
/// Tap a segment or slide across the bar; every change gives a selection tick.
/// With [clearable], tapping the selected segment sets null. A null
/// [onChanged] makes the bar read-only (no gestures). The bar is never
/// mirrored: 1 is on the left in every locale and handedness.
class ScoreBar extends StatefulWidget {
  /// Creates a bar showing [value] (null = nothing filled).
  const ScoreBar({
    required this.value,
    required this.semanticLabel,
    this.onChanged,
    this.clearable = false,
    this.height = Sizes.minTouch,
    super.key,
  });

  /// Selected score, 1-10, or null.
  final int? value;

  /// Called with the new score (or null when cleared).
  final ValueChanged<int?>? onChanged;

  /// Whether tapping the selected segment clears the value.
  final bool clearable;

  /// Bar height; keep it at or above [Sizes.minTouch] when editable.
  final double height;

  /// Accessible name of the bar (the attribute it scores).
  final String semanticLabel;

  @override
  State<ScoreBar> createState() => _ScoreBarState();
}

class _ScoreBarState extends State<ScoreBar> {
  /// Last value emitted during a gesture (the parent may not have rebuilt yet).
  int? _latest;

  int _segmentAt(double dx, double width) =>
      (dx / width * maxScore).floor().clamp(0, maxScore - 1) + minScore;

  void _emit(int? next) {
    if (next == _latest) return;
    _latest = next;
    HapticFeedback.selectionClick();
    widget.onChanged?.call(next);
  }

  void _tap(double dx, double width) {
    _latest = widget.value;
    final segment = _segmentAt(dx, width);
    _emit(widget.clearable && segment == widget.value ? null : segment);
  }

  void _drag(double dx, double width) {
    _emit(_segmentAt(dx, width));
  }

  void _step(int delta) {
    final current = widget.value;
    if (current == null && delta < 0) return;
    final next = ((current ?? (delta > 0 ? 0 : maxScore)) + delta).clamp(
      minScore,
      maxScore,
    );
    _latest = current;
    _emit(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall;
    final value = widget.value;
    final editable = widget.onChanged != null;

    Widget segment(int n) {
      final filled = value != null && n <= value;
      const end = Radius.circular(Radii.field);
      const inner = Radius.circular(Spacing.xs);
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(left: n == minScore ? 0 : Spacing.xs / 2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: filled ? scheme.secondary : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.horizontal(
                left: n == minScore ? end : inner,
                right: n == maxScore ? end : inner,
              ),
            ),
            child: Center(
              child: Text(
                '$n',
                maxLines: 1,
                style: style?.copyWith(
                  color: filled ? scheme.onSecondary : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final segments = SizedBox(
      height: widget.height,
      child: ExcludeSemantics(
        child: Row(
          children: [for (var n = minScore; n <= maxScore; n++) segment(n)],
        ),
      ),
    );
    final Widget bar = !editable
        ? segments
        : LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition.dx, box.maxWidth),
              onHorizontalDragStart: (d) {
                _latest = widget.value;
                _drag(d.localPosition.dx, box.maxWidth);
              },
              onHorizontalDragUpdate: (d) =>
                  _drag(d.localPosition.dx, box.maxWidth),
              child: segments,
            ),
          );
    return Semantics(
      container: true,
      slider: editable,
      readOnly: !editable,
      label: widget.semanticLabel,
      // Flutter requires value, increasedValue and decreasedValue together.
      value: value == null ? null : l10n.ratingScoreOutOf(value),
      increasedValue: value == null || !editable
          ? null
          : l10n.ratingScoreOutOf((value + 1).clamp(minScore, maxScore)),
      decreasedValue: value == null || !editable
          ? null
          : l10n.ratingScoreOutOf((value - 1).clamp(minScore, maxScore)),
      hint: editable && widget.clearable ? l10n.ratingTapToClear : null,
      onIncrease: editable ? () => _step(1) : null,
      onDecrease: editable ? () => _step(-1) : null,
      child: bar,
    );
  }
}

/// A labelled [ScoreBar] as a form field: label and value above, error below.
///
/// [large] is the headline variant (overall score): bigger value and bar.
class ScoreField extends StatefulWidget {
  /// Creates the field; [validator] sees the current score.
  const ScoreField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.clearable = false,
    this.validator,
    this.large = false,
    super.key,
  });

  /// What is scored.
  final String label;

  /// Current score, or null.
  final int? value;

  /// Called with the new score (null when cleared).
  final ValueChanged<int?> onChanged;

  /// Whether the score is optional (tapping the selected segment clears it).
  final bool clearable;

  /// Returns an error text, or null when valid.
  final String? Function(int?)? validator;

  /// Headline size for the main score.
  final bool large;

  @override
  State<ScoreField> createState() => _ScoreFieldState();
}

/// A [FormField] that follows an outside value without notifying the Form.
class _SyncedField extends FormField<int> {
  const _SyncedField({
    required super.initialValue,
    required super.builder,
    super.validator,
    super.autovalidateMode,
  });

  @override
  FormFieldState<int> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends FormFieldState<int> {
  @override
  void didUpdateWidget(_SyncedField old) {
    super.didUpdateWidget(old);
    // An outside change is not an edit: set the value (what the validator
    // sees) without telling the Form.
    if (widget.initialValue != old.initialValue) {
      setValue(widget.initialValue);
    }
  }
}

class _ScoreFieldState extends State<ScoreField> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    const tabular = [FontFeature.tabularFigures()];
    return _SyncedField(
      initialValue: widget.value,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: widget.validator,
      builder: (field) {
        final value = widget.value;
        final shown = value == null ? '–' : l10n.ratingScoreOutOf(value);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.label, style: theme.textTheme.labelLarge),
                ),
                Text(
                  shown,
                  style:
                      (widget.large
                              ? theme.textTheme.headlineMedium
                              : theme.textTheme.labelLarge)
                          ?.copyWith(fontFeatures: tabular),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xs),
            ScoreBar(
              value: value,
              semanticLabel: widget.label,
              clearable: widget.clearable,
              height: widget.large ? Sizes.scoreBarLarge : Sizes.minTouch,
              onChanged: (v) {
                field.didChange(v);
                widget.onChanged(v);
              },
            ),
            if (field.errorText != null)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.xs),
                child: Text(
                  field.errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
