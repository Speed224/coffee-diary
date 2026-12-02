import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/confirm_dialog.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../timer/brew_timer.dart';
import 'brew_timeline.dart';
import 'brew_timer_bar_parts.dart';
import 'timer_action_button.dart';

/// The brew timer bar pinned under the brew form (spec m4 §4.3, R8).
///
/// Elapsed time and the timeline (or a caption) on top, tap to edit times
/// while not running; then a handed multi-action row of icon-only buttons
/// (tooltips name them), outer to inner:
/// - the big button with the NEXT action from the method's phases: Start
///   (flower with a bloom, else play), End pour (crossed drop), End bloom
///   (crossed flower), Start pour (drop), Pause when nothing else is left,
///   and Save (floppy disk) once paused. Green while it concerns the bloom;
/// - Save before start, Pause while running, Resume after a pause;
/// - Undo last tap and Reset timer (with a confirm) once started.
///
/// It knows no repository: [save] is the form's save (null while saving)
/// and [onEvent] receives every accepted tap.
///
/// While the keyboard is open (`viewInsets.bottom > 0`) it shrinks to one
/// compact row (time, smaller buttons; 72 dp) so the form keeps room. It
/// drops Save (like every FormPage, Save hides while typing) and Reset, and
/// keeps the timer controls and Undo; same handedness, same 500 ms guard.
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

  TimerActionSpec _saveSpec(AppLocalizations l10n) => (
    icon: saveIcon,
    label: l10n.commonSave,
    onTap: widget.save == null ? null : _save,
    crossed: false,
  );

  TimerActionSpec _big(AppLocalizations l10n) {
    final t = widget.timer;
    TimerActionSpec next(IconData icon, String label, {bool crossed = false}) =>
        (
          icon: icon,
          label: label,
          onTap: () => _emit(t.next()),
          crossed: crossed,
        );
    return switch (t.nextAction) {
      TimerAction.start => next(
        t.phases.bloom ? Icons.local_florist : Icons.play_arrow,
        l10n.timerStart,
      ),
      TimerAction.endPour => next(Icons.format_color_reset, l10n.timerEndPour),
      TimerAction.endBloom => next(
        Icons.local_florist,
        l10n.timerEndBloom,
        crossed: true,
      ),
      TimerAction.startPour => next(Icons.water_drop, l10n.timerStartPour),
      TimerAction.pause => next(Icons.pause, l10n.timerPause),
      null => _saveSpec(l10n),
    };
  }

  TimerActionSpec? _secondary(AppLocalizations l10n) {
    final t = widget.timer;
    if (t.status == TimerStatus.idle) return _saveSpec(l10n);
    if (t.showsPause) {
      return (
        icon: Icons.pause,
        label: l10n.timerPause,
        onTap: () => _emit(t.pause()),
        crossed: false,
      );
    }
    if (t.canResume) {
      return (
        icon: Icons.play_arrow,
        label: l10n.timerResume,
        onTap: () => _emit(t.resume()),
        crossed: false,
      );
    }
    return null;
  }

  /// Undo and (unless [compact]) Reset, outer to inner.
  List<TimerActionSpec> _more(AppLocalizations l10n, {required bool compact}) {
    final t = widget.timer;
    return [
      if (t.canUndo)
        (
          icon: Icons.undo,
          label: l10n.timerUndo,
          onTap: () => _emit(t.undo()),
          crossed: false,
        ),
      if (t.canReset && !compact)
        (
          icon: Icons.restart_alt,
          label: l10n.timerReset,
          onTap: _reset,
          crossed: false,
        ),
    ];
  }

  Future<void> _reset() async {
    if (!widget.timer.acceptsTap()) return;
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.timerResetTitle,
      message: l10n.timerResetMessage,
      confirmLabel: l10n.timerReset,
      destructive: true,
    );
    if (confirmed && mounted) _emit(widget.timer.reset());
  }

  Widget _editTimes(AppLocalizations l10n, Widget child, {double? minWidth}) =>
      timerEditTarget(l10n, widget.onEditTimes, child, minWidth: minWidth);

  Widget _compactBar(
    BuildContext context,
    AppLocalizations l10n,
    List<TimingSegment> segments,
  ) {
    final t = widget.timer;
    final running = t.status == TimerStatus.running;
    final time = Text(
      formatBrewDuration(t.elapsed()),
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
    final hasMarks = timerCaption(l10n, t, segments) == null;
    final timeCell = running
        ? time
        : _editTimes(l10n, Center(widthFactor: 1, child: time));
    // Typing hides Save (FormPage rule): only timer controls stay.
    final big = t.nextAction == null
        ? null
        : timerActionButton(
            context,
            _big(l10n),
            big: true,
            compact: true,
            bloom: t.nextIsBloom,
          );
    final secondary = _secondary(l10n);
    final second = secondary == null || t.status == TimerStatus.idle
        ? null
        : timerActionButton(context, secondary, big: false, compact: true);
    final outer = big ?? second;
    return ActionBarFrame(
      child: Stack(
        children: [
          HandedActionArea(
            dense: true,
            child: HandedActionPair(
              primary: outer ?? timeCell,
              secondary: big == null ? null : second,
              more: [
                if (outer != null)
                  for (final spec in _more(l10n, compact: true))
                    timerActionButton(context, spec, big: false, compact: true),
              ],
              inner: outer == null ? null : timeCell,
            ),
          ),
          if (hasMarks)
            Positioned(
              top: 1,
              left: Spacing.m,
              right: Spacing.m,
              child: BrewTimeline(
                segments: segments,
                bloomOpen: t.bloomOpen,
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
    final segments = timerSegments(timer);
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return _compactBar(context, l10n, segments);
    }
    final bloom = running && timer.bloomOpen;
    final caption = timerCaption(l10n, timer, segments);
    final secondary = _secondary(l10n);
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
          BrewTimeline(segments: segments, bloomOpen: bloom)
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
    return ActionBarFrame(
      child: Column(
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
              primary: timerActionButton(
                context,
                _big(l10n),
                big: true,
                bloom: timer.nextIsBloom,
              ),
              secondary: secondary == null
                  ? null
                  : timerActionButton(context, secondary, big: false),
              more: [
                for (final spec in _more(l10n, compact: false))
                  timerActionButton(context, spec, big: false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
