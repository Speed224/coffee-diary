import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../timer/brew_timer.dart';
import 'brew_timeline.dart';
import 'timer_action_button.dart';

/// The brew timer bar pinned under the brew form (spec m4 §4.3).
///
/// Elapsed time and a caption on top (tap to edit times while not running),
/// then the handed pill (start, end bloom, pour, stop, then Save) with a
/// smaller secondary on its inner side (Save before start, Stop while
/// running, Resume after stop). It knows no repository: [save] is the
/// form's save (null while saving) and [onEvent] receives every accepted tap.
///
/// While the keyboard is open (`viewInsets.bottom > 0`) it shrinks to one
/// compact row (time, icon-only secondary, smaller pill; 72 dp) so the form
/// keeps room. Same actions, same handedness, same 500 ms guard.
class BrewTimerBar extends StatefulWidget {
  /// Creates the bar over [timer].
  const BrewTimerBar({
    required this.timer,
    required this.save,
    required this.onEvent,
    required this.onEditTimes,
    super.key,
  });

  /// The state machine the bar drives.
  final BrewTimer timer;

  /// Saves the brew; null disables the Save buttons.
  final VoidCallback? save;

  /// Called with the event of each accepted timer tap (feedback, dirty flag).
  final ValueChanged<TimerEvent> onEvent;

  /// Opens the edit-times page; only offered while the timer is not running.
  final VoidCallback onEditTimes;

  @override
  State<BrewTimerBar> createState() => _BrewTimerBarState();
}

class _BrewTimerBarState extends State<BrewTimerBar>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_onTick);
  int _shownSeconds = 0;

  @override
  void initState() {
    super.initState();
    widget.timer.addListener(_sync);
    if (widget.timer.status == TimerStatus.running) _ticker.start();
  }

  @override
  void didUpdateWidget(BrewTimerBar old) {
    super.didUpdateWidget(old);
    if (old.timer != widget.timer) {
      old.timer.removeListener(_sync);
      widget.timer.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    widget.timer.removeListener(_sync);
    _ticker.dispose();
    super.dispose();
  }

  // Runs the ticker only while the timer runs; every state change redraws.
  void _sync() {
    final running = widget.timer.status == TimerStatus.running;
    if (running && !_ticker.isActive) {
      _ticker.start();
    } else if (!running && _ticker.isActive) {
      _ticker.stop();
    }
    if (mounted) {
      setState(() => _shownSeconds = widget.timer.elapsed().inSeconds);
    }
  }

  void _onTick(Duration _) {
    final seconds = widget.timer.elapsed().inSeconds;
    if (seconds != _shownSeconds) setState(() => _shownSeconds = seconds);
  }

  void _emit(TimerEvent? event) {
    if (event != null) widget.onEvent(event);
  }

  void _save() {
    if (widget.timer.acceptsTap()) widget.save?.call();
  }

  TimerActionSpec _pill(AppLocalizations l10n) {
    final t = widget.timer;
    return switch (t.nextAction) {
      TimerAction.start => (
        icon: Icons.play_arrow,
        label: l10n.timerStart,
        onTap: () => _emit(t.primary()),
      ),
      TimerAction.endBloom => (
        icon: Icons.local_florist_outlined,
        label: l10n.timerEndBloom,
        onTap: () => _emit(t.primary()),
      ),
      TimerAction.pour => (
        icon: Icons.water_drop_outlined,
        label: l10n.timerPour(t.pours.length + 1),
        onTap: () => _emit(t.primary()),
      ),
      TimerAction.stop => (
        icon: Icons.stop,
        label: l10n.timerStop,
        onTap: () => _emit(t.primary()),
      ),
      null => (
        icon: Icons.check,
        label: l10n.commonSave,
        onTap: widget.save == null ? null : _save,
      ),
    };
  }

  TimerActionSpec? _secondary(AppLocalizations l10n) {
    final t = widget.timer;
    if (t.status == TimerStatus.idle) {
      return (
        icon: Icons.check,
        label: l10n.commonSave,
        onTap: widget.save == null ? null : _save,
      );
    }
    if (t.showsStop) {
      return (
        icon: Icons.stop,
        label: l10n.timerStop,
        onTap: () => _emit(t.stop()),
      );
    }
    if (t.canResume) {
      return (
        icon: Icons.replay,
        label: l10n.timerResume,
        onTap: () => _emit(t.resume()),
      );
    }
    return null;
  }

  // Text shown instead of the timeline while there is no mark to draw.
  String? _caption(AppLocalizations l10n) {
    final t = widget.timer;
    if (t.bloomEnd != null || t.pours.isNotEmpty) return null;
    if (t.status == TimerStatus.running) {
      return t.nextAction == TimerAction.endBloom
          ? l10n.timerPhaseBloom
          : l10n.timerPhaseBrewing;
    }
    return l10n.timerTapToEdit;
  }

  // The segments of the marks so far; recomputed with the shown second.
  List<TimingSegment> _segments() {
    final t = widget.timer;
    if (t.status != TimerStatus.running) return timingSegments(t.toTiming());
    return timingSegments(
      BrewTiming(
        bloomEndMs: t.bloomEnd?.inMilliseconds,
        pourMs: [for (final p in t.pours) p.inMilliseconds],
      ),
      nowMs: t.elapsed().inMilliseconds,
    );
  }

  bool get _bloomOpen =>
      widget.timer.status == TimerStatus.running &&
      widget.timer.nextAction == TimerAction.endBloom;

  // Tappable elapsed time that opens the edit-times page.
  Widget _editTimes(AppLocalizations l10n, Widget child, {double? minWidth}) =>
      Semantics(
        button: true,
        label: l10n.timerEditTimes,
        excludeSemantics: true,
        child: InkWell(
          onTap: widget.onEditTimes,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: Sizes.minTouch,
              minWidth: minWidth ?? 0,
            ),
            child: child,
          ),
        ),
      );

  Widget _frame(BuildContext context, Widget child) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: child,
    );
  }

  Widget _compactBar(
    BuildContext context,
    AppLocalizations l10n,
    TimerActionSpec? secondary,
    bool running,
  ) {
    final time = Text(
      formatBrewDuration(widget.timer.elapsed()),
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
    final hasMarks = _caption(l10n) == null;
    return _frame(
      context,
      Stack(
        children: [
          HandedActionArea(
            dense: true,
            child: HandedActionPair(
              inner: running
                  ? time
                  : _editTimes(l10n, Center(widthFactor: 1, child: time)),
              primary: timerActionButton(
                context,
                _pill(l10n),
                big: true,
                compact: true,
              ),
              secondary: secondary == null
                  ? null
                  : timerActionButton(
                      context,
                      secondary,
                      big: false,
                      compact: true,
                    ),
            ),
          ),
          if (hasMarks)
            Positioned(
              top: 1,
              left: Spacing.m,
              right: Spacing.m,
              child: BrewTimeline(
                segments: _segments(),
                bloomOpen: _bloomOpen,
                captionVisible: false,
                stripHeight: 3,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final timer = widget.timer;
    final running = timer.status == TimerStatus.running;
    final bloom = running && timer.nextAction == TimerAction.endBloom;
    final secondary = _secondary(l10n);
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return _compactBar(context, l10n, secondary, running);
    }
    final caption = _caption(l10n);
    final display = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatBrewDuration(timer.elapsed()),
          style: theme.textTheme.displayMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (caption == null)
          BrewTimeline(segments: _segments(), bloomOpen: bloom)
        else
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: bloom ? scheme.tertiary : scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
    return _frame(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Spacing.s),
            child: running
                ? display
                : _editTimes(l10n, display, minWidth: Sizes.timerMinWidth),
          ),
          HandedActionArea(
            child: HandedActionPair(
              primary: timerActionButton(context, _pill(l10n), big: true),
              secondary: secondary == null
                  ? null
                  : timerActionButton(context, secondary, big: false),
            ),
          ),
        ],
      ),
    );
  }
}
