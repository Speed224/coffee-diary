import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Lays [child] out at the full available width and, when it is taller than
/// the box, shrinks only its text (text scale 1.0 down to [minScale] in
/// [step]s) until it fits, so spacing, chips and right-aligned parts keep their
/// place. Below [minScale] it falls back to scaling the whole child.
///
/// The fit settles over a few frames (one retry per frame, post-layout); use
/// `pumpAndSettle` in tests. [onSettled] tells after each frame whether the
/// fit is final, so a capture can wait for it.
///
/// With [shrinkWrap] the box is only as tall as the child (up to the
/// available height), so a sibling can take the rest; otherwise it fills it.
class FitTextHeight extends StatefulWidget {
  /// Creates the fitter.
  const FitTextHeight({
    required this.child,
    this.minScale = 0.7,
    this.step = 0.05,
    this.onSettled,
    this.shrinkWrap = false,
    super.key,
  });

  /// Content, laid out with unbounded height.
  final Widget child;

  /// Smallest text scale tried before falling back to scaling.
  final double minScale;

  /// Text scale decrement per retry.
  final double step;

  /// Called after every frame that laid the child out: true when the child
  /// fits (or the whole-child fallback is on), false while still shrinking.
  final ValueChanged<bool>? onSettled;

  /// Whether the box hugs the child's height instead of filling the space.
  final bool shrinkWrap;

  @override
  State<FitTextHeight> createState() => FitTextHeightState();
}

/// State of [FitTextHeight]; [textScale] is visible for tests.
class FitTextHeightState extends State<FitTextHeight> {
  final _childKey = GlobalKey();
  double _scale = 1;
  bool _fallback = false;
  Size? _box;
  bool _pending = false;

  /// Text scale currently applied to the child.
  double get textScale => _scale;

  /// Whether the last resort (scaling the whole child) is active.
  bool get scaledDown => _fallback;

  @override
  void didUpdateWidget(FitTextHeight oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scale = 1;
    _fallback = false;
  }

  void _check() {
    if (!mounted) return;
    final box = _box;
    final size = _childKey.currentContext?.size;
    final fits =
        _fallback ||
        (box != null && size != null && size.height <= box.height + 0.5);
    widget.onSettled?.call(fits);
    if (fits || box == null || size == null) return;
    setState(() {
      final next = ((_scale - widget.step) * 100).round() / 100;
      if (next < widget.minScale - 1e-6) {
        _fallback = true;
      } else {
        _scale = next;
      }
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (_box != constraints.biggest) {
        _box = constraints.biggest;
        _scale = 1;
        _fallback = false;
      }
      if (!_pending) {
        _pending = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _pending = false;
          _check();
        });
      }
      final media = MediaQuery.of(context);
      Widget content = MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(_scale)),
        child: KeyedSubtree(key: _childKey, child: widget.child),
      );
      if (_fallback) {
        content = FittedBox(
          alignment: Alignment.topLeft,
          child: SizedBox(width: constraints.maxWidth, child: content),
        );
        return SizedBox.fromSize(size: constraints.biggest, child: content);
      }
      if (widget.shrinkWrap) {
        // Lays the child out unbounded and takes min(child, available).
        return SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: SizedBox(width: constraints.maxWidth, child: content),
        );
      }
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minHeight: 0,
          maxHeight: double.infinity,
          child: SizedBox(width: constraints.maxWidth, child: content),
        ),
      );
    },
  );
}
