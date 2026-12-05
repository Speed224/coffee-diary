import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/brew/extraction.dart';
import '../../../core/brew/grind_hints.dart';
import '../../../core/brew/pour_grams_controller.dart';
import '../../../core/brew/recipe_plan.dart' show RecipePlan;
import '../../../core/brew/retention.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/brew_values.dart';
import '../../../core/equipment/brew_values_fields.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_field.dart';
import '../../../core/equipment/water_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/keep_awake.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/platform/speech.dart';
import '../../../core/platform/timer_cues.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/depletion.dart';
import '../../../core/stock/depletion_prompt.dart';
import '../../../core/stock/lot_field.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/number_field.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/numbers.dart';
import 'brew_form_grams.dart';
import 'brew_times_page.dart';
import 'timer/brew_clock.dart';
import 'timer/brew_timer.dart';
import 'timer/guide_voice.dart';
import 'timer/guide_voice_toggle.dart';
import 'timer/timer_feedback.dart';
import 'widgets/brew_pours_block.dart';
import 'widgets/brew_recipe_field.dart';
import 'widgets/brew_timer_bar.dart';
import 'widgets/grind_hint_chips.dart';
import 'widgets/guided_brew_view.dart';

/// What "Brew again" hands the form: the copied values and recipe, the title
/// of the source and whether the bag was switched (BT2-BT5).
typedef BrewAgain = ({
  BrewValues values,
  String? recipeId,
  String sourceTitle,
  bool bagSwitched,
});

/// The brew form itself; [BrewFormScreen] picks its starting values.
class BrewForm extends ConsumerStatefulWidget {
  /// Creates the form.
  const BrewForm({
    super.key,
    required this.initialMethodId,
    required this.initialLotId,
    required this.initialWaterId,
    this.entry,
    this.again,
  });

  /// The brew being edited, or null for a new one.
  final BrewEntry? entry;

  /// The method the form starts on.
  final String initialMethodId;

  /// The coffee bag the form starts on, if any.
  final String? initialLotId;

  /// The water the form starts on, if any.
  final String? initialWaterId;

  /// The brew a new one starts from ("Brew again"): its values, recipe link
  /// and title for the info line; null otherwise.
  final BrewAgain? again;

  @override
  ConsumerState<BrewForm> createState() => _BrewFormState();
}

class _BrewFormState extends ConsumerState<BrewForm> {
  final _page = FormPageController();
  late final _notes = TextEditingController(text: widget.entry?.brew.notes);
  late final _stored = widget.entry?.brew;
  late final TimerFeedback _feedback;
  late final GuideVoice _voice;
  // Created once in didChangeDependencies, where the locale is available.
  TextEditingController? _tdsOrNull;
  TextEditingController get _tds => _tdsOrNull!;
  BrewValuesController? _valuesOrNull;
  BrewValuesController get _values => _valuesOrNull!;
  BrewTimer? _timerOrNull;
  BrewTimer get _timer => _timerOrNull!;
  BrewFormGrams? _linkOrNull;
  BrewFormGrams get _link => _linkOrNull!;
  PourGramsController get _grams => _link.grams;
  late String _methodId = widget.initialMethodId;
  late String? _lotId = widget.initialLotId;
  late String? _waterId = widget.initialWaterId;
  late String? _recipeId = _stored?.recipeId ?? widget.again?.recipeId;
  late String? _grinderId =
      _stored?.grinderId ?? widget.again?.values.grinderId;
  DateTime? _startedAt;

  /// Phases the stored brew has marks for (B11); they stay editable.
  TimerPhases get _storedPhases =>
      _stored?.timing.present ?? const TimerPhases();

  @override
  void initState() {
    super.initState();
    _feedback = TimerFeedback(
      () => ref.read(settingsProvider),
      ref.read(keepAwakeProvider),
      ref.read(timerCuesProvider),
    );
    unawaited(_feedback.prepare());
    _voice = GuideVoice(
      speech: ref.read(speechProvider),
      settings: () => ref.read(settingsProvider),
      l10n: () => context.l10n,
      onLost: (_) {
        if (mounted) snack(context, context.l10n.guideVoiceUnavailable);
      },
    );
    if (widget.again?.bagSwitched ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) snack(context, context.l10n.brewAgainBagSwitched);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_valuesOrNull != null) return;
    final locale = Localizations.localeOf(context).toString();
    _valuesOrNull = BrewValuesController(
      locale: locale,
      initial: _stored?.values ?? widget.again?.values ?? const BrewValues(),
    )..addListener(_grinderChanged);
    _tdsOrNull = TextEditingController(
      text: _stored?.tdsPercent == null
          ? ''
          : NumberFormat('0.##', locale).format(_stored!.tdsPercent),
    );
    final method = ref
        .read(brewMethodsProvider)
        .requireValue
        .firstWhere((m) => m.id == _methodId);
    // The guide is attached before the listener: no rebuild during build.
    _timerOrNull = BrewTimer(
      clock: ref.read(brewClockProvider),
      phases: TimerPhases.of(method) | _storedPhases,
      initial: _stored?.timing ?? const BrewTiming(),
    )..guide = _linkedRecipe?.plan.only(method.fields);
    _timer.addListener(_timerChanged);
    _linkOrNull = BrewFormGrams(
      locale: locale,
      timer: _timer,
      water: _values.textOf(BrewField.water),
      initial: _stored?.timing ?? const BrewTiming(),
    );
    // The linked recipe's plan fills the grams, the copied values stay.
    final plan = _linkedRecipe?.plan;
    if (widget.again != null && plan != null) _link.offerPlan(plan);
  }

  @override
  void dispose() {
    // Never leave the screen locked awake, whatever the setting says.
    unawaited(_feedback.release());
    unawaited(_voice.release());
    _notes.dispose();
    _tdsOrNull?.dispose();
    _valuesOrNull?.dispose();
    _linkOrNull?.dispose();
    _timerOrNull?.dispose();
    super.dispose();
  }

  void _timerChanged() {
    if (mounted) setState(() {});
  }

  /// Under the water: the "Pours add up to" hint; under an empty yield: the
  /// estimate from the water, the dose and [_retention] (ADR-0047).
  String? _helperOf(BrewField field, BrewValues values) {
    final l10n = context.l10n;
    if (field == BrewField.water) {
      return _link.waterHint(l10n, values.waterGrams);
    }
    if (field != BrewField.beverage || values.beverageGrams != null) {
      return null;
    }
    final estimate = estimateYield(
      water: values.waterGrams,
      dose: values.doseGrams,
      perGram: _retention,
    );
    return estimate == null
        ? null
        : l10n.brewYieldEstimate(l10n.unitGramsDecimal(estimate));
  }

  /// The TDS field with its live helper: the extraction yield, or the hint
  /// to enter Coffee in cup first (R19).
  Widget _tdsField(BrewValues values) => ListenableBuilder(
    listenable: _tds,
    builder: (context, _) {
      final l10n = context.l10n;
      final tds = parseDecimal(_tds.text);
      final ey = extractionYield(
        tds: tds,
        beverage: values.beverageGrams,
        dose: values.doseGrams,
      );
      final helper = ey != null
          ? brewExtractionText(
              l10n,
              Localizations.localeOf(context).toString(),
              ey,
            )
          : tds != null && values.beverageGrams == null
          ? l10n.brewExtractionNeedsCup
          : null;
      return NumberField(
        label: l10n.fieldTds,
        controller: _tds,
        decimals: tdsDecimals,
        min: tdsMin,
        max: tdsMax,
        suffixText: '%',
        helperText: helper,
      );
    },
  );

  /// The grind hint chips (BT39); null without a coffee, a grinder or
  /// history. A tap fills the setting, clicks and RPM.
  Widget? _grindHintsField(BrewValues values) {
    final coffeeId = _coffeeId;
    final grinderId = values.grinderId;
    if (coffeeId == null || grinderId == null) return null;
    final hints = grindHints(
      _diary,
      coffeeId: coffeeId,
      grinderId: grinderId,
      excludeBrewId: _stored?.id,
    );
    if (hints.isEmpty) return null;
    return GrindHintChips(
      hints: hints,
      values: values,
      onPicked: (h) {
        _values.textOf(BrewField.grindSetting).text = h.setting ?? '';
        _values.grindClicks = h.clicks;
        _values.grindRpm = h.rpm;
        _page.markDirty();
      },
    );
  }

  /// The user's average retention on this method (other brews), set in
  /// build from the diary; null below [minRetentionBrews] brews.
  double? _retention;

  /// The diary and the coffee of the chosen bag, set in build (grind hints).
  List<BrewEntry> _diary = const [];
  String? _coffeeId;

  /// The grinder picker is not a form field, so flag its edits here.
  void _grinderChanged() {
    if (_values.grinderId == _grinderId) return;
    _grinderId = _values.grinderId;
    _page.markDirty();
  }

  void _setMethod(BrewMethod method) {
    if (method.id == _methodId) return;
    setState(() {
      _methodId = method.id;
      _recipeId = null;
    });
    _timer.phases = TimerPhases.of(method) | _storedPhases;
    _syncGuide();
    _page.markDirty();
  }

  void _pickRecipe(Recipe recipe) {
    setState(() => _recipeId = recipe.id);
    _values.load(recipe.values);
    // The plan fills the grams only while none are typed (ADR-0047).
    _link.offerPlan(recipe.plan);
    _syncGuide();
    _page.markDirty();
  }

  void _onEvent(TimerEvent event) {
    // The brew time is the start of the run; an undo of Start or a reset
    // forgets it (an undo of a later tap keeps it).
    if (event == TimerEvent.started) _startedAt = _timer.startedAt;
    if (_timer.status == TimerStatus.idle) _startedAt = null;
    // A reset clears the grams too; the linked recipe's plan comes back.
    if (event == TimerEvent.reset) {
      _link.loadPlan(_linkedPlan);
      _syncGuide();
    }
    _page.markDirty();
    unawaited(_giveFeedback(event));
    unawaited(_voice.update(_timer));
  }

  /// Feedback is best effort: a failing haptic must not break the timer.
  Future<void> _giveFeedback(TimerEvent event) async {
    try {
      await _feedback.on(event, running: _timer.status == TimerStatus.running);
    } on Exception catch (e) {
      debugPrint('Timer feedback failed: $e');
    }
  }

  Recipe? get _linkedRecipe =>
      (ref.read(recipesProvider).value ?? const <Recipe>[])
          .where((r) => r.id == _recipeId)
          .firstOrNull;

  /// The plan of the linked recipe; empty without one.
  RecipePlan get _linkedPlan => _linkedRecipe?.plan ?? const RecipePlan();

  /// Hands the linked recipe's plan, cut to the method's water steps, to the
  /// timer: a guided one drives the next Start; changing it while paused
  /// after a guided run makes the rest of the run manual (GR11). A running
  /// timer keeps its plan.
  void _syncGuide() {
    if (_timer.status == TimerStatus.running) return;
    final method = ref
        .read(brewMethodsProvider)
        .requireValue
        .firstWhere((m) => m.id == _methodId);
    _timer.guide = _linkedRecipe?.plan.only(method.fields);
  }

  Future<void> _editTimes() async {
    if (_timer.status == TimerStatus.running) return;
    final initial = _grams.applyTo(_timer.toTiming());
    final result = await Navigator.of(context).push<BrewTiming>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BrewTimesPage(initial: initial, phases: _timer.phases),
      ),
    );
    if (result == null || !mounted) return;
    _timer.load(result);
    _grams.load(result);
    _syncGuide();
    if (result.isEmpty) {
      _startedAt = null;
      unawaited(_feedback.release());
    }
    _page.markDirty();
  }

  Future<void> _save() async {
    if (_timer.status == TimerStatus.running) return;
    final repo = ref.read(brewsRepositoryProvider);
    final draft = BrewDraft(
      methodId: _methodId,
      lotId: _lotId,
      recipeId: _recipeId,
      values: _values.toValues(),
      timing: _grams.applyTo(_timer.toTiming()),
      notes: _notes.text,
      waterId: _waterId,
      tdsPercent: parseDecimal(_tds.text),
    );
    final stored = _stored;
    // Asked for after the first reminder-enabled brew; read before awaiting.
    final scheduler = ref.read(reminderSchedulerProvider);
    final askPermission =
        stored == null && ref.read(settingsProvider).activeReminderMinutes > 0;
    final DepletionResult depletion;
    if (stored == null) {
      depletion = (await repo.create(draft, brewedAt: _startedAt)).depletion;
    } else {
      depletion = await repo.update(stored.id, draft);
    }
    if (!mounted) {
      if (askPermission) unawaited(scheduler.request());
      return;
    }
    await resolveDepletion(context, ref, depletion);
    // Not awaited: the system prompt must not delay closing the form (R12).
    if (askPermission) unawaited(scheduler.request());
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final method = methods.where((m) => m.id == _methodId).firstOrNull;
    final recipes = ref.watch(recipesProvider).value ?? const [];
    final hasRecipes = recipes.any((r) => r.methodId == _methodId);
    final diary = ref.watch(diaryProvider).value ?? const <BrewEntry>[];
    // A recipe that arrives or changes (sync) re-reads its plan.
    ref.listen(recipesProvider, (_, _) => _syncGuide());
    _diary = diary;
    _coffeeId = (ref.watch(lotChoicesProvider).value ?? const <LotChoice>[])
        .where((c) => c.stock.lot.id == _lotId)
        .firstOrNull
        ?.coffee
        .id;
    final guiding = _timer.guided && _timer.status == TimerStatus.running;
    _retention = averageRetention([
      for (final e in diary)
        if (e.brew.id != _stored?.id) e.brew,
    ], _methodId);
    return FormPage(
      title: _stored == null ? l10n.brewNew : l10n.brewEditTitle,
      guardDiscard: true,
      expand: guiding,
      appBarActions: [
        if (_timer.guided)
          GuideVoiceButton(
            onChanged: (on) {
              if (on) _voice.forget();
              unawaited(_voice.update(_timer));
            },
          ),
      ],
      controller: _page,
      onSave: _save,
      actions: (context, save) => BrewTimerBar(
        timer: _timer,
        save: save,
        onEvent: _onEvent,
        onEditTimes: _editTimes,
      ),
      children: guiding
          ? [Expanded(child: GuidedBrewView(timer: _timer))]
          : [
              if (widget.again case final again?)
                _CopiedLine(title: again.sourceTitle),
              MethodField(
                selectedId: _methodId,
                enabled: _timer.status != TimerStatus.running,
                onChanged: (id) {
                  final next = methods.where((m) => m.id == id).firstOrNull;
                  if (next != null) _setMethod(next);
                },
              ),
              ListenableBuilder(
                listenable: _values,
                builder: (context, _) => LotField(
                  selectedId: _lotId,
                  dose: _values.toValues().doseGrams,
                  counted: _stored?.lotId == _lotId
                      ? _stored?.doseGrams ?? 0
                      : 0,
                  onChanged: (id) {
                    setState(() => _lotId = id);
                    _page.markDirty();
                  },
                ),
              ),
              if (hasRecipes || _recipeId != null)
                BrewRecipeField(
                  methodId: _methodId,
                  recipeId: _recipeId,
                  onPicked: _pickRecipe,
                  onCleared: () {
                    setState(() => _recipeId = null);
                    _syncGuide();
                    _page.markDirty();
                  },
                ),
              if (_link.pausedMarks case final marks?)
                BrewPoursBlock(timing: marks, grams: _grams),
              if (method != null)
                ListenableBuilder(
                  listenable: _grams,
                  builder: (context, _) => BrewValuesFields(
                    method: method,
                    controller: _values,
                    extraFields: _stored?.values.present ?? const {},
                    helperOf: _helperOf,
                    afterOf: (field, values) => switch (field) {
                      BrewField.beverage => _tdsField(values),
                      BrewField.grindSetting => _grindHintsField(values),
                      _ => null,
                    },
                  ),
                ),
              // A method without Coffee in cup keeps a stored TDS (B11).
              if (method != null &&
                  _stored?.tdsPercent != null &&
                  !method
                      .valueFieldsWith(_stored?.values.present ?? const {})
                      .contains(BrewField.beverage))
                ListenableBuilder(
                  listenable: _values,
                  builder: (context, _) => _tdsField(_values.toValues()),
                ),
              WaterField(
                selectedId: _waterId,
                onChanged: (id) {
                  setState(() => _waterId = id);
                  _page.markDirty();
                },
              ),
              TextFormField(
                controller: _notes,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(labelText: l10n.fieldNotes),
              ),
            ],
    );
  }
}

/// The green line of a "Brew again" form: where the values came from.
class _CopiedLine extends StatelessWidget {
  const _CopiedLine({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_outline, size: Sizes.icon, color: color),
        const SizedBox(width: Spacing.s),
        Expanded(
          child: Text(
            context.l10n.brewAgainCopied(title),
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
