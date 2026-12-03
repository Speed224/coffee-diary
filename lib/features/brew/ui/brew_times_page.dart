import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/pour_grams_fields.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/duration_field.dart';
import '../../../core/ui/field_pair.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/durations.dart';
import '../../../core/utils/numbers.dart';

/// One pour being edited; the key keeps its fields while others go.
class _Pour {
  _Pour(PourInterval? initial, String Function(double?) format)
    : start = DurationController(initial: _ms(initial?.startMs)),
      end = DurationController(initial: _ms(initial?.endMs)),
      grams = TextEditingController(text: format(initial?.grams));

  final DurationController start;
  final DurationController end;
  final TextEditingController grams;
  final Key key = UniqueKey();

  void dispose() {
    start.dispose();
    end.dispose();
    grams.dispose();
  }
}

Duration? _ms(int? ms) => ms == null ? null : Duration(milliseconds: ms);

/// Edits the times of a brew by hand (also the manual entry, spec m4 §3.4):
/// the bloom water end and the bloom end, a start and an end per pour, and
/// the total (ADR-0044), with the grams of the bloom water and of each pour
/// (ADR-0047).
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
  late final _bloomPour = DurationController(
    initial: _ms(_initial.bloomPourEndMs),
  );
  late final _bloom = DurationController(initial: _ms(_initial.bloomEndMs));
  late final _bloomGrams = TextEditingController(
    text: _format(_initial.bloomPourGrams),
  );
  late final List<_Pour> _pours = [
    for (final p in _initial.pours) _Pour(p, _format),
  ];

  String _format(double? g) => g == null
      ? ''
      : NumberFormat(
          '0.#',
          Localizations.localeOf(context).toString(),
        ).format(g);

  @override
  void dispose() {
    _total.dispose();
    _bloomPour.dispose();
    _bloom.dispose();
    _bloomGrams.dispose();
    for (final p in _pours) {
      p.dispose();
    }
    super.dispose();
  }

  bool get _anyMark =>
      (widget.phases.bloom &&
          (_bloom.text.trim().isNotEmpty ||
              _bloomPour.text.trim().isNotEmpty)) ||
      (widget.phases.pours && _pours.isNotEmpty);

  String get _minText => formatBrewDuration(const Duration(seconds: 1));

  String? _checkTotal(AppLocalizations l10n, Duration? d) {
    if (d == null) return _anyMark ? l10n.validationTotalNeeded : null;
    return d <= Duration.zero ? l10n.validationMin(_minText) : null;
  }

  // A time must be after zero and not after the total (a missing total is
  // reported once, on the Total field).
  String? _checkTime(AppLocalizations l10n, Duration d) {
    final total = _total.duration;
    if (total != null && total > Duration.zero && d > total) {
      return l10n.validationTimeBeforeTotal;
    }
    return d <= Duration.zero ? l10n.validationMin(_minText) : null;
  }

  String? _checkBloomPour(AppLocalizations l10n, Duration? d) {
    if (d == null) return null;
    final bloom = _bloom.duration;
    if (bloom != null && d > bloom) return l10n.validationTimeBeforeBloomEnd;
    return _checkTime(l10n, d);
  }

  String? _checkBloom(AppLocalizations l10n, Duration? d) {
    if (d == null) {
      final needed =
          _bloomPour.duration != null || _bloomGrams.text.trim().isNotEmpty;
      return needed ? l10n.validationRequired : null;
    }
    return _checkTime(l10n, d);
  }

  // A pour as ms; an unknown end counts as just after the start.
  static ({int start, int end}) _span(int start, Duration? end) =>
      (start: start, end: end?.inMilliseconds ?? start + 1);

  String? _checkStart(AppLocalizations l10n, _Pour pour, Duration? d) {
    if (d == null) return null;
    final total = _total.duration;
    if (total != null && total > Duration.zero && d >= total) {
      return l10n.validationTimeBeforeTotal;
    }
    final bloom = widget.phases.bloom ? _bloom.duration : null;
    if (bloom != null && d < bloom) return l10n.validationTimeAfterBloom;
    final me = _span(d.inMilliseconds, pour.end.duration);
    for (final other in _pours) {
      final start = other.start.duration;
      if (other == pour || start == null) continue;
      if (start == d) return l10n.validationDuplicate;
      final it = _span(start.inMilliseconds, other.end.duration);
      if (me.start < it.end && it.start < me.end) {
        return l10n.validationPourOverlap;
      }
    }
    return d.isNegative ? l10n.validationMin(_minText) : null;
  }

  String? _checkEnd(AppLocalizations l10n, _Pour pour, Duration? d) {
    if (d == null) return null;
    final start = pour.start.duration;
    if (start != null && d <= start) return l10n.validationTimeAfterStart;
    return _checkTime(l10n, d);
  }

  BrewTiming _timing() {
    final bloom = widget.phases.bloom;
    return BrewTiming(
      totalMs: _total.duration?.inMilliseconds,
      bloomPourEndMs: bloom ? _bloomPour.duration?.inMilliseconds : null,
      bloomEndMs: bloom ? _bloom.duration?.inMilliseconds : null,
      bloomPourGrams: bloom ? parseDecimal(_bloomGrams.text) : null,
      pours: [
        if (widget.phases.pours)
          for (final p in _pours)
            if (p.start.duration case final d?)
              PourInterval(
                d.inMilliseconds,
                p.end.duration?.inMilliseconds,
                parseDecimal(p.grams.text),
              ),
      ]..sort((a, b) => a.startMs.compareTo(b.startMs)),
    );
  }

  Future<void> _save() async {
    Navigator.of(context).pop(checkBrewTiming(_timing()));
  }

  void _addPour() {
    setState(() => _pours.add(_Pour(null, _format)));
    _page.markDirty();
  }

  void _removePour(_Pour pour) {
    setState(() => _pours.remove(pour));
    // The fields are still mounted until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => pour.dispose());
    _page.markDirty();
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
            _bloomPour,
            _bloom,
            _bloomGrams,
            for (final p in _pours) ...[p.start, p.end],
          ]),
          builder: (context, _) => _fields(l10n, phases),
        ),
        HandedAlign(
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(const BrewTiming()),
            child: Text(l10n.brewClearTimes),
          ),
        ),
      ],
    );
  }

  Widget _fields(AppLocalizations l10n, TimerPhases phases) {
    final timing = _timing();
    String? helper(int? ms) => ms == null || ms <= 0
        ? null
        : l10n.brewSplit(formatBrewDuration(Duration(milliseconds: ms)));
    final drawdown = timing.drawdownMs;
    return TimesBlock(
      bloom: phases.bloom
          ? Column(
              spacing: Spacing.s,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Spacing.s,
                  children: [
                    Expanded(
                      child: DurationField(
                        label: l10n.brewBloomPour,
                        controller: _bloomPour,
                        icon: Icons.water_drop_outlined,
                        accent: true,
                        validator: (d) => _checkBloomPour(l10n, d),
                      ),
                    ),
                    SizedBox(
                      width: Sizes.pourGramsField,
                      child: PourGramsField(controller: _bloomGrams),
                    ),
                  ],
                ),
                DurationField(
                  label: l10n.brewBloom,
                  controller: _bloom,
                  icon: Icons.local_florist_outlined,
                  accent: true,
                  validator: (d) => _checkBloom(l10n, d),
                ),
              ],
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
                      child: Column(
                        spacing: Spacing.s,
                        children: [
                          FieldPair(
                            DurationField(
                              label: l10n.brewPourStart(i + 1),
                              controller: pour.start,
                              required: true,
                              validator: (d) => _checkStart(l10n, pour, d),
                            ),
                            DurationField(
                              label: l10n.brewPourEnd,
                              controller: pour.end,
                              helperText: helper(
                                _durationOf(
                                  pour.start.duration,
                                  pour.end.duration,
                                ),
                              ),
                              validator: (d) => _checkEnd(l10n, pour, d),
                            ),
                          ),
                          PourGramsField(controller: pour.grams),
                        ],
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
      poursFooter: phases.pours && _pours.length < maxPours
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
        helperText: drawdown == null || drawdown < 0
            ? null
            : l10n.brewDrawdownAt(
                formatBrewDuration(Duration(milliseconds: drawdown)),
              ),
        validator: (d) => _checkTotal(l10n, d),
      ),
    );
  }
}

int? _durationOf(Duration? start, Duration? end) =>
    start == null || end == null ? null : (end - start).inMilliseconds;
