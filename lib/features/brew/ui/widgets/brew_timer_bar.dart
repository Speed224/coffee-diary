import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/settings/app_settings.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../timer/brew_timer.dart';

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

  ({IconData icon, String label, VoidCallback? onTap}) _pill(
    AppLocalizations l10n,
  ) {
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

  ({IconData icon, String label, VoidCallback? onTap})? _secondary(
    AppLocalizations l10n,
  ) {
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

  String _caption(AppLocalizations l10n) {
    final t = widget.timer;
    if (t.status == TimerStatus.running) {
      return t.nextAction == TimerAction.endBloom
          ? l10n.timerPhaseBloom
          : l10n.timerPhaseBrewing;
    }
    final marks = [
      if (t.bloomEnd != null) l10n.brewBloomAt(formatBrewDuration(t.bloomEnd!)),
      for (var i = 0; i < t.pours.length; i++)
        l10n.brewPourAt(i + 1, formatBrewDuration(t.pours[i])),
    ];
    return marks.isEmpty ? l10n.timerTapToEdit : marks.join(' · ');
  }

  Widget _button(
    BuildContext context, {
    required ({IconData icon, String label, VoidCallback? onTap}) spec,
    required bool big,
    required bool tonal,
    bool compact = false,
  }) {
    final text = Theme.of(context).textTheme;
    final style = FilledButton.styleFrom(
      minimumSize: big
          ? (compact
                ? const Size(
                    Sizes.timerMinWidth * 0.75,
                    Sizes.timerHeight * 0.75,
                  )
                : const Size(Sizes.timerMinWidth, Sizes.timerHeight))
          : const Size(Sizes.minTouch, Sizes.minTouch),
      textStyle: big
          ? (compact ? text.titleMedium : text.titleLarge)
          : text.labelLarge,
      enableFeedback: false,
    );
    final label = FittedBox(fit: BoxFit.scaleDown, child: Text(spec.label));
    final icon = Icon(spec.icon);
    if (compact && !big) {
      return IconButton.filledTonal(
        onPressed: spec.onTap,
        style: style,
        icon: icon,
        tooltip: spec.label,
      );
    }
    return tonal
        ? FilledButton.tonalIcon(
            onPressed: spec.onTap,
            style: style,
            icon: icon,
            label: label,
          )
        : FilledButton.icon(
            onPressed: spec.onTap,
            style: style,
            icon: icon,
            label: label,
          );
  }

  Widget _compactBar(
    BuildContext context,
    AppLocalizations l10n,
    ({IconData icon, String label, VoidCallback? onTap})? secondary,
    bool running,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = Text(
      formatBrewDuration(widget.timer.elapsed()),
      style: theme.textTheme.headlineSmall?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final timeCell = running
        ? time
        : Semantics(
            button: true,
            label: l10n.timerEditTimes,
            excludeSemantics: true,
            child: InkWell(
              onTap: widget.onEditTimes,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.minTouch),
                child: Center(widthFactor: 1, child: time),
              ),
            ),
          );
    final pair = HandedActionPair(
      primary: _button(
        context,
        spec: _pill(l10n),
        big: true,
        tonal: false,
        compact: true,
      ),
      secondary: secondary == null
          ? null
          : _button(
              context,
              spec: secondary,
              big: false,
              tonal: true,
              compact: true,
            ),
    );
    return Material(
      color: scheme.surfaceContainer,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: HandedActionArea(
        dense: true,
        child: Consumer(
          builder: (context, ref, _) {
            final left = ref.watch(handednessProvider) == Handedness.left;
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Spacing.m,
                children: left ? [pair, timeCell] : [timeCell, pair],
              ),
            );
          },
        ),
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
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    final display = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatBrewDuration(timer.elapsed()),
          style: theme.textTheme.displayMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          _caption(l10n),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: bloom ? scheme.tertiary : scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    if (compact) return _compactBar(context, l10n, secondary, running);
    return Material(
      color: scheme.surfaceContainer,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Spacing.s),
            child: running
                ? Semantics(liveRegion: false, child: display)
                : Semantics(
                    button: true,
                    label: l10n.timerEditTimes,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: widget.onEditTimes,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: Sizes.minTouch,
                          minWidth: Sizes.timerMinWidth,
                        ),
                        child: display,
                      ),
                    ),
                  ),
          ),
          HandedActionArea(
            child: HandedActionPair(
              primary: _button(
                context,
                spec: _pill(l10n),
                big: true,
                tonal: false,
              ),
              secondary: secondary == null
                  ? null
                  : _button(context, spec: secondary, big: false, tonal: true),
            ),
          ),
        ],
      ),
    );
  }
}
