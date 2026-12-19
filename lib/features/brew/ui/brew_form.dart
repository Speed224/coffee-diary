import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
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
import '../../../core/platform/timer_cues.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/snack.dart';
import '../../../core/utils/numbers.dart';
import 'brew_blend_controller.dart';
import 'brew_form_grams.dart';
import 'brew_form_save.dart';
import 'brew_times_page.dart';
import 'timer/brew_clock.dart';
import 'timer/brew_timer.dart';
import 'timer/guide_voice.dart';
import 'timer/timer_feedback.dart';
import 'widgets/brew_blend_fields.dart';
import 'widgets/brew_copied_line.dart';
import 'widgets/brew_grind_hints_field.dart';
import 'widgets/brew_pours_block.dart';
import 'widgets/brew_recipe_field.dart';
import 'widgets/brew_tds_field.dart';
import 'widgets/brew_timer_bar.dart';
import 'widgets/brew_voice.dart';
import 'widgets/guided_brew_view.dart';

/// What "Brew again" hands the form: the copied values and recipe, the title
/// of the source, whether the bag was switched (BT2-BT5) and the suggested
/// change applied, in words (R22).
typedef BrewAgain = ({
  BrewValues values,
  String? recipeId,
  String sourceTitle,
  bool bagSwitched,
  String? change,
});

/// The brew form itself; [BrewFormScreen] picks its starting values.
class BrewForm extends ConsumerStatefulWidget {
  /// Creates the form.
  const BrewForm({
    super.key,
    required this.initialMethodId,
    required this.initialParts,
    required this.initialWaterId,
    this.entry,
    this.again,
  });

  /// The brew being edited, or null for a new one.
  final BrewEntry? entry;

  /// The method the form starts on.
  final String initialMethodId;

  /// The bags the form starts on with their grams (R20): none, or one for a
  /// single coffee.
  final List<({String lotId, double grams})> initialParts;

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
  BrewBlendController? _blendOrNull;
  BrewBlendController get _blend => _blendOrNull!;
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
    _voice = brewGuideVoice(context, ref);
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
      text: tdsInitialText(locale, _stored?.tdsPercent),
    );
    _blendOrNull = BrewBlendController(
      locale: locale,
      dose: _values.textOf(BrewField.dose),
      initial: widget.initialParts,
    )..addListener(_blendChanged);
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
    _blendOrNull?.dispose();
    _valuesOrNull?.dispose();
    _linkOrNull?.dispose();
    _timerOrNull?.dispose();
    super.dispose();
  }

  // Only a change of the bag set (grind hints, blend labels) rebuilds the
  // form; typing grams does not.
  String? _blendBags;
  void _blendChanged() {
    final bags = _blend.rows.map((r) => r.lotId).join(',');
    if (bags == _blendBags) return;
    _blendBags = bags;
    if (mounted) setState(() {});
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

  /// The user's average retention on this method (other brews), set in
  /// build from the diary; null below [minRetentionBrews] brews.
  double? _retention;

  /// The diary and the coffee of the chosen bag, set in build (grind hints).
  List<BrewEntry> _diary = const [];
  Set<String> _coffeeIds = const {};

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
    _blend.resync();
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
    await saveBrew(
      context,
      ref,
      BrewDraft(
        methodId: _methodId,
        parts: _blend.drafts,
        recipeId: _recipeId,
        values: _values.toValues(),
        timing: _grams.applyTo(_timer.toTiming()),
        notes: _notes.text,
        waterId: _waterId,
        tdsPercent: parseDecimal(_tds.text),
      ),
      stored: _stored,
      startedAt: _startedAt,
    );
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
    final choices = ref.watch(lotChoicesProvider).value ?? const <LotChoice>[];
    _coffeeIds = {
      for (final c in choices)
        if (_blend.rows.any((r) => r.lotId == c.stock.lot.id)) c.coffee.id,
    };
    final guiding = _timer.guided && _timer.status == TimerStatus.running;
    _retention = averageRetention([
      for (final e in diary)
        if (e.brew.id != _stored?.id) e.brew,
    ], _methodId);
    return FormPage(
      title: _stored == null ? l10n.brewNew : l10n.brewEditTitle,
      guardDiscard: true,
      expand: guiding,
      appBarActions: [if (_timer.guided) brewVoiceButton(_voice, _timer)],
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
                BrewCopiedLine(title: again.sourceTitle, change: again.change),
              MethodField(
                selectedId: _methodId,
                enabled: _timer.status != TimerStatus.running,
                onChanged: (id) {
                  final next = methods.where((m) => m.id == id).firstOrNull;
                  if (next != null) _setMethod(next);
                },
              ),
              BrewBlendFields(
                controller: _blend,
                onChanged: _page.markDirty,
                stored: {
                  for (final p in widget.entry?.parts ?? const <BrewPart>[])
                    p.lot.id: p.grams,
                },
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
                    computedLabels: _blend.isBlend
                        ? {BrewField.dose: l10n.brewDoseSum}
                        : const {},
                    extraFields: _stored?.values.present ?? const {},
                    helperOf: _helperOf,
                    afterOf: (field, values) => switch (field) {
                      BrewField.beverage => BrewTdsField(
                        controller: _tds,
                        values: values,
                      ),
                      BrewField.grindSetting => brewGrindHintsField(
                        diary: _diary,
                        coffeeIds: _coffeeIds,
                        values: values,
                        controller: _values,
                        excludeBrewId: _stored?.id,
                        onPicked: _page.markDirty,
                      ),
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
                  builder: (context, _) => BrewTdsField(
                    controller: _tds,
                    values: _values.toValues(),
                  ),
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
