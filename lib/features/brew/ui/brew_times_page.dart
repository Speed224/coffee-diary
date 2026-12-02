import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_timing.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/duration_field.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/durations.dart';

/// One pour mark being edited; the key keeps its field while others go.
class _Pour {
  _Pour(Duration? initial) : controller = DurationController(initial: initial);

  final DurationController controller;
  final Key key = UniqueKey();
}

/// Edits the times of a brew by hand (also the manual entry, spec m4 §3.4).
///
/// Pop result: the checked [BrewTiming] (pours sorted), or an empty one for
/// "Clear times"; null when the page is left without saving.
class BrewTimesPage extends StatefulWidget {
  const BrewTimesPage({required this.initial, required this.phases, super.key});

  /// The times shown first; marks of phases not in [phases] are ignored.
  final BrewTiming initial;

  /// The phases (bloom, pours) whose fields are shown.
  final TimerPhases phases;

  @override
  State<BrewTimesPage> createState() => _BrewTimesPageState();
}

class _BrewTimesPageState extends State<BrewTimesPage> {
  final _page = FormPageController();
  late final BrewTiming _initial = widget.initial.only(widget.phases);
  late final _total = DurationController(initial: _ms(_initial.totalMs));
  late final _bloom = DurationController(initial: _ms(_initial.bloomEndMs));
  late final List<_Pour> _pours = [
    for (final ms in _initial.pourMs) _Pour(Duration(milliseconds: ms)),
  ];

  static Duration? _ms(int? ms) =>
      ms == null ? null : Duration(milliseconds: ms);

  @override
  void dispose() {
    _total.dispose();
    _bloom.dispose();
    for (final p in _pours) {
      p.controller.dispose();
    }
    super.dispose();
  }

  bool get _anyMark =>
      (widget.phases.bloom && _bloom.text.trim().isNotEmpty) ||
      (widget.phases.pours && _pours.isNotEmpty);

  String? _checkTotal(AppLocalizations l10n, Duration? d) {
    if (d == null) return _anyMark ? l10n.validationTotalNeeded : null;
    return d <= Duration.zero
        ? l10n.validationMin(formatBrewDuration(const Duration(seconds: 1)))
        : null;
  }

  // A mark must be after zero (or the bloom) and before the total.
  String? _checkMark(AppLocalizations l10n, Duration d, {Duration? after}) {
    final total = _total.duration;
    // A missing total is reported once, on the Total field.
    if (total != null && total > Duration.zero && d >= total) {
      return l10n.validationTimeBeforeTotal;
    }
    if (after != null && d <= after) return l10n.validationTimeAfterBloom;
    if (d <= Duration.zero) {
      return l10n.validationMin(formatBrewDuration(const Duration(seconds: 1)));
    }
    return null;
  }

  String? _checkBloom(AppLocalizations l10n, Duration? d) =>
      d == null ? null : _checkMark(l10n, d);

  String? _checkPour(AppLocalizations l10n, _Pour pour, Duration? d) {
    if (d == null) return null;
    final bloom = widget.phases.bloom ? _bloom.duration : null;
    final taken = [
      for (final p in _pours)
        if (p != pour) p.controller.duration,
    ];
    if (taken.contains(d)) return l10n.validationDuplicate;
    return _checkMark(l10n, d, after: bloom);
  }

  BrewTiming _timing() {
    final total = _total.duration;
    return BrewTiming(
      totalMs: total?.inMilliseconds,
      bloomEndMs: widget.phases.bloom ? _bloom.duration?.inMilliseconds : null,
      pourMs: [
        if (widget.phases.pours)
          for (final p in _pours)
            if (p.controller.duration case final d?) d.inMilliseconds,
      ],
    );
  }

  Future<void> _save() async {
    Navigator.of(context).pop(checkBrewTiming(_timing()));
  }

  void _addPour() {
    setState(() => _pours.add(_Pour(null)));
    _page.markDirty();
  }

  void _removePour(_Pour pour) {
    setState(() => _pours.remove(pour));
    // The field is still mounted until the next frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => pour.controller.dispose(),
    );
    _page.markDirty();
  }

  // `+m:ss` of the first segment matching [at], null when none.
  String? _split(
    List<TimingSegment> segments,
    bool Function(TimingSegment) at,
  ) {
    final seg = segments.where(at).firstOrNull;
    return seg == null
        ? null
        : formatBrewDuration(Duration(milliseconds: seg.endMs - seg.startMs));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final phases = widget.phases;
    return FormPage(
      title: l10n.brewTimesTitle,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([
            _total,
            _bloom,
            for (final p in _pours) p.controller,
          ]),
          builder: (context, _) => _fields(l10n, phases),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(const BrewTiming()),
            child: Text(l10n.brewClearTimes),
          ),
        ),
      ],
    );
  }

  Widget _fields(AppLocalizations l10n, TimerPhases phases) {
    final segments = timingSegments(_timing());
    String? split(int? ms, SegmentEnd kind) => ms == null
        ? null
        : _split(segments, (s) => s.kind == kind && s.endMs == ms);
    String? tail() {
      final text = _split(segments, (s) => s.kind == SegmentEnd.end);
      return text == null ? null : l10n.brewSplitAfterLast(text);
    }

    return TimesBlock(
      bloom: phases.bloom
          ? DurationField(
              label: l10n.brewBloom,
              controller: _bloom,
              icon: Icons.local_florist_outlined,
              accent: true,
              helperText: _helper(
                l10n,
                split(_bloom.duration?.inMilliseconds, SegmentEnd.bloom),
              ),
              validator: (d) => _checkBloom(l10n, d),
            )
          : null,
      pours: phases.pours
          ? [
              for (final (i, pour) in _pours.indexed)
                Row(
                  key: pour.key,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Spacing.s,
                  children: [
                    Expanded(
                      child: DurationField(
                        label: '${i + 1}',
                        controller: pour.controller,
                        required: true,
                        helperText: _helper(
                          l10n,
                          split(
                            pour.controller.duration?.inMilliseconds,
                            SegmentEnd.pour,
                          ),
                        ),
                        validator: (d) => _checkPour(l10n, pour, d),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.commonDelete,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _removePour(pour),
                    ),
                  ],
                ),
            ]
          : const [],
      poursFooter: phases.pours && _pours.length < maxPourMarks
          ? Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                onPressed: _addPour,
                icon: const Icon(addIcon),
                tooltip: l10n.brewAddPour,
              ),
            )
          : null,
      total: DurationField(
        label: l10n.brewTotalTime,
        controller: _total,
        helperText: tail(),
        validator: (d) => _checkTotal(l10n, d),
      ),
    );
  }
}

String? _helper(AppLocalizations l10n, String? time) =>
    time == null ? null : l10n.brewSplit(time);
