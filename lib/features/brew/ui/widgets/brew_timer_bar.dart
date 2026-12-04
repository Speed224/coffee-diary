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
/// - then the small buttons of `_smalls`: Save before start; while running
///   Start pour (skip-ahead: closes the open bloom or pour), Pause and Undo;
///   while paused Resume, Undo and Reset timer (with a confirm). At most four
///   buttons in all.
///
/// A guided run (ADR-0049) keeps only the control row (big Pause, Next step,
/// Undo): the guide view shows the time and the steps. Its ticker calls
/// `BrewTimer.tick` and passes the cues to [onEvent]. Before Start the
/// caption says "Guided · 6 steps · 3:00".
///
/// It knows no repository: [save] is the form's save (null while saving)
/// and [onEvent] receives every accepted tap.
///
/// While the keyboard is open (`viewInsets.bottom > 0`) it shrinks to one
/// compact row (time, smaller buttons; 72 dp) so the form keeps room. It
/// drops Save (like every FormPage, Save hides while typing) and Reset, and
/// keeps the timer controls (Undo only without a skip-ahead); same
/// handedness, same 500 ms guard.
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
    // The guide fires its steps here; the form gives the cues.
    widget.timer.tick().forEach(widget.onEvent);
    if (!mounted) return;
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
        t.nextIsBloom ? Icons.local_florist : Icons.play_arrow,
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

  /// The small buttons beside the big one, outer to inner (R8):
  /// - idle: Save;
  /// - running: Start pour (skip-ahead, when it applies), Pause (unless the
  ///   big button is Pause), Undo;
  /// - paused: Resume (after a live run), Undo, Reset.
  /// [compact] (keyboard open) drops Save and Reset and keeps at most two:
  /// Undo only when there is no skip-ahead.
  List<TimerActionSpec> _smalls(
    AppLocalizations l10n, {
    required bool compact,
  }) {
    final t = widget.timer;
    TimerActionSpec spec(IconData icon, String label, VoidCallback onTap) =>
        (icon: icon, label: label, onTap: onTap, crossed: false);
    final undo = spec(Icons.undo, l10n.timerUndo, () => _emit(t.undo()));
    switch (t.status) {
      case TimerStatus.idle:
        return [if (!compact) _saveSpec(l10n)];
      case TimerStatus.running:
        final skipPour = t.canSkipToPour;
        final skipStep = t.canSkipStep;
        final skip = skipPour || skipStep;
        return [
          if (skipPour)
            spec(
              Icons.water_drop,
              l10n.timerStartPour,
              () => _emit(t.startPour()),
            ),
          if (skipStep)
            spec(
              Icons.skip_next,
              l10n.timerNextStep,
              () => _emit(t.skipStep()),
            ),
          if (t.showsPause)
            spec(Icons.pause, l10n.timerPause, () => _emit(t.pause())),
          if (t.canUndo && !(compact && skip)) undo,
        ];
      case TimerStatus.paused:
        return [
          if (t.canResume)
            spec(Icons.play_arrow, l10n.timerResume, () => _emit(t.resume())),
          if (t.canUndo) undo,
          if (t.canReset && !compact)
            spec(Icons.restart_alt, l10n.timerReset, _reset),
        ];
    }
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
    // Both factors: a loaded brew (paused, nothing to resume or undo) has no
    // compact button, so this cell is the whole bar; a Center without a
    // heightFactor took every dp above the keyboard and left the form 0 high
    // (owner, rc.13).
    final timeCell = running
        ? time
        : _editTimes(
            l10n,
            Center(widthFactor: 1, heightFactor: 1, child: time),
          );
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
    final smalls = [
      for (final spec in _smalls(l10n, compact: true))
        timerActionButton(context, spec, big: false, compact: true),
    ];
    final outer = big ?? smalls.firstOrNull;
    final rest = big == null ? smalls.skip(1).toList() : smalls;
    return ActionBarFrame(
      child: Stack(
        children: [
          HandedActionArea(
            dense: true,
            child: HandedActionPair(
              primary: outer ?? timeCell,
              secondary: rest.firstOrNull,
              more: rest.skip(1).toList(),
              inner: outer == null ? null : timeCell,
            ),
          ),
          if (hasMarks)
            Positioned(
              top: 1,
              left: Spacing.edgeSafe,
              right: Spacing.edgeSafe,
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
    final smalls = [
      for (final spec in _smalls(l10n, compact: false))
        timerActionButton(context, spec, big: false),
    ];
    final controls = HandedActionArea(
      child: HandedActionPair(
        primary: timerActionButton(
          context,
          _big(l10n),
          big: true,
          bloom: timer.nextIsBloom,
        ),
        secondary: smalls.firstOrNull,
        more: smalls.skip(1).toList(),
      ),
    );
    // A guided run shows time, strip and steps in the guide view: only the
    // controls stay here.
    if (running && timer.guided) return ActionBarFrame(child: controls);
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
          controls,
        ],
      ),
    );
  }
}
