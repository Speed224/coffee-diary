import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_defaults.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/brew/pour_grams.dart' show PourPlan;
import '../../../core/brew/pour_grams_fields.dart';
import '../../../core/brew/retention.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_values.dart';
import '../../../core/equipment/brew_values_fields.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_field.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/water_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/keep_awake.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/platform/timer_cues.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/depletion.dart';
import '../../../core/stock/depletion_prompt.dart';
import '../../../core/stock/lot_field.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/picker_field.dart';
import '../../../core/utils/fold.dart';
import 'brew_times_page.dart';
import 'timer/brew_clock.dart';
import 'timer/brew_timer.dart';
import 'timer/timer_feedback.dart';
import 'widgets/brew_pours_block.dart';
import 'widgets/brew_timer_bar.dart';

/// Logs a new brew, or edits brew [brewId] (spec m4 §3.3).
///
/// This wrapper waits for everything the form starts from and picks the
/// defaults (B2); the form itself reads them once.
class BrewFormScreen extends ConsumerWidget {
  const BrewFormScreen({this.brewId, super.key});

  final String? brewId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = brewId;
    if (id != null) {
      ref.listen(brewEntryProvider(id), (_, next) {
        if (next.hasValue && next.value == null) leaveMissing(context);
      });
    }
    final methods = ref.watch(brewMethodsProvider).value;
    final lastUsed = ref.watch(methodLastUsedProvider).value;
    final choices = ref.watch(lotChoicesProvider).value;
    final entry = id == null ? null : ref.watch(brewEntryProvider(id)).value;
    final waters = ref.watch(watersProvider).value;
    final diary = id == null
        ? ref.watch(diaryProvider).value
        : const <BrewEntry>[];
    if (methods == null ||
        methods.isEmpty ||
        lastUsed == null ||
        choices == null ||
        diary == null ||
        waters == null ||
        (id != null && entry == null)) {
      return Scaffold(appBar: AppBar());
    }
    final sorted = sortMethods(methods, l10n, lastUsed: lastUsed);
    final defaults = chooseBrewDefaults(
      sortedMethods: sorted,
      lastLotId: diary.firstOrNull?.brew.lotId,
      choices: choices,
      lastWaterId: diary.firstOrNull?.brew.waterId,
      waters: waters,
    );
    return _BrewForm(
      entry: entry,
      initialMethodId: entry?.brew.methodId ?? defaults.methodId,
      initialLotId: entry == null ? defaults.lotId : entry.brew.lotId,
      initialWaterId: entry == null ? defaults.waterId : entry.brew.waterId,
    );
  }
}

class _BrewForm extends ConsumerStatefulWidget {
  const _BrewForm({
    required this.initialMethodId,
    required this.initialLotId,
    required this.initialWaterId,
    this.entry,
  });

  /// The brew being edited, or null for a new one.
  final BrewEntry? entry;

  final String initialMethodId;
  final String? initialLotId;
  final String? initialWaterId;

  @override
  ConsumerState<_BrewForm> createState() => _BrewFormState();
}

class _BrewFormState extends ConsumerState<_BrewForm> {
  final _page = FormPageController();
  late final _notes = TextEditingController(text: widget.entry?.brew.notes);
  late final _stored = widget.entry?.brew;
  late final TimerFeedback _feedback;
  // Created once in didChangeDependencies, where the locale is available.
  BrewValuesController? _valuesOrNull;
  BrewValuesController get _values => _valuesOrNull!;
  BrewTimer? _timerOrNull;
  BrewTimer get _timer => _timerOrNull!;
  PourGramsController? _gramsOrNull;
  PourGramsController get _grams => _gramsOrNull!;
  final _pourWater = PourWaterLink();
  late String _methodId = widget.initialMethodId;
  late String? _lotId = widget.initialLotId;
  late String? _waterId = widget.initialWaterId;
  late String? _recipeId = _stored?.recipeId;
  late String? _grinderId = _stored?.grinderId;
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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_valuesOrNull != null) return;
    final locale = Localizations.localeOf(context).toString();
    _valuesOrNull = BrewValuesController(
      locale: locale,
      initial: _stored?.values ?? const BrewValues(),
    )..addListener(_grinderChanged);
    _gramsOrNull = PourGramsController(locale: locale)
      ..load(_stored?.timing ?? const BrewTiming())
      ..addListener(_linkWater);
    final method = ref
        .read(brewMethodsProvider)
        .requireValue
        .firstWhere((m) => m.id == _methodId);
    _timerOrNull = BrewTimer(
      clock: ref.read(brewClockProvider),
      phases: TimerPhases.of(method) | _storedPhases,
      initial: _stored?.timing ?? const BrewTiming(),
    )..addListener(_timerChanged);
  }

  @override
  void dispose() {
    // Never leave the screen locked awake, whatever the setting says.
    unawaited(_feedback.release());
    _notes.dispose();
    _valuesOrNull?.dispose();
    _timerOrNull?.dispose();
    _gramsOrNull?.dispose();
    super.dispose();
  }

  void _timerChanged() {
    _linkWater();
    if (mounted) setState(() {});
  }

  /// The marks the pours block shows: paused or loaded times only.
  BrewTiming? get _pausedMarks =>
      _timer.status == TimerStatus.paused ? _timer.marks : null;

  /// Runs the water link on the pours the form shows: paused or loaded
  /// marks, none when idle (reset, cleared times); skipped while running.
  /// Called on every grams and timer change (pause, undo, reset, edited
  /// times), so a water the form filled follows the pours (ADR-0047).
  void _linkWater() {
    final marks = switch (_timer.status) {
      TimerStatus.paused => _timer.marks,
      TimerStatus.idle => const BrewTiming(),
      _ => null,
    };
    if (marks == null) return;
    _pourWater.fill(marks, _grams, _values.textOf(BrewField.water));
  }

  /// Under the water: the "Pours add up to" hint; under an empty yield: the
  /// estimate from the water, the dose and [_retention] (ADR-0047).
  String? _helperOf(BrewField field, BrewValues values) {
    final l10n = context.l10n;
    final marks = _pausedMarks;
    if (field == BrewField.water && marks != null) {
      return _pourWater.hint(l10n, marks, _grams, values.waterGrams);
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
    _page.markDirty();
  }

  Future<void> _pickRecipe(List<Recipe> recipes) async {
    final tags = ref.read(sourceTagsProvider('recipes')).value;
    final picked = await showPickSheet<Recipe>(
      context: context,
      title: context.l10n.fieldRecipe,
      options: recipes,
      labelOf: (r) => r.name,
      tagOf: (r) => sourceTagChip(context, tags, r.id),
      searchable: true,
    );
    if (picked == null || !mounted) return;
    setState(() => _recipeId = picked.value.id);
    _values.load(picked.value.values);
    // The plan fills the grams only while none are typed (ADR-0047).
    if (_gramsUntouched) _loadPlan(picked.value.pourPlan);
    _page.markDirty();
  }

  void _onEvent(TimerEvent event) {
    // The brew time is the start of the run; an undo of Start or a reset
    // forgets it (an undo of a later tap keeps it).
    if (event == TimerEvent.started) _startedAt = _timer.startedAt;
    if (_timer.status == TimerStatus.idle) _startedAt = null;
    // A reset clears the grams too; the linked recipe's plan comes back.
    if (event == TimerEvent.reset) _loadPlan(_linkedPlan);
    _page.markDirty();
    unawaited(_giveFeedback(event));
  }

  /// Feedback is best effort: a failing haptic must not break the timer.
  Future<void> _giveFeedback(TimerEvent event) async {
    try {
      await _feedback.on(event, running: _timer.status == TimerStatus.running);
    } on Exception catch (e) {
      debugPrint('Timer feedback failed: $e');
    }
  }

  /// The last plan the form loaded into the grams; null before any.
  PourPlan? _loadedPlan;

  /// Whether the grams hold nothing the user typed: blank, or still the
  /// plan the form loaded (like [PourWaterLink]'s own value).
  bool get _gramsUntouched =>
      _grams.isBlank || (_loadedPlan != null && _grams.toPlan() == _loadedPlan);

  void _loadPlan(PourPlan plan) {
    _loadedPlan = plan;
    _grams.loadPlan(plan);
  }

  /// The pour plan of the linked recipe; empty without one.
  PourPlan get _linkedPlan =>
      (ref.read(recipesProvider).value ?? const <Recipe>[])
          .where((r) => r.id == _recipeId)
          .firstOrNull
          ?.pourPlan ??
      const PourPlan();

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

  Widget _recipeField(AppLocalizations l10n, List<Recipe> all) {
    final recipes = [
      for (final r in all)
        if (r.methodId == _methodId) r,
    ]..sort((a, b) => compareFolded(a.name, b.name));
    final linked = all.where((r) => r.id == _recipeId).firstOrNull;
    return PickerField(
      label: l10n.fieldRecipe,
      value: linked?.name,
      onTap: () => _pickRecipe(recipes),
      onClear: linked == null
          ? null
          : () {
              setState(() => _recipeId = null);
              _page.markDirty();
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final method = methods.where((m) => m.id == _methodId).firstOrNull;
    final recipes = ref.watch(recipesProvider).value ?? const [];
    // Loaded here so the recipe sheet has the source tags at once.
    ref.watch(sourceTagsProvider('recipes'));
    final hasRecipes = recipes.any((r) => r.methodId == _methodId);
    final diary = ref.watch(diaryProvider).value ?? const <BrewEntry>[];
    _retention = averageRetention([
      for (final e in diary)
        if (e.brew.id != _stored?.id) e.brew,
    ], _methodId);
    return FormPage(
      title: _stored == null ? l10n.brewNew : l10n.brewEditTitle,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      actions: (context, save) => BrewTimerBar(
        timer: _timer,
        save: save,
        onEvent: _onEvent,
        onEditTimes: _editTimes,
      ),
      children: [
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
            counted: _stored?.lotId == _lotId ? _stored?.doseGrams ?? 0 : 0,
            onChanged: (id) {
              setState(() => _lotId = id);
              _page.markDirty();
            },
          ),
        ),
        if (hasRecipes || _recipeId != null) _recipeField(l10n, recipes),
        if (_pausedMarks case final marks?)
          BrewPoursBlock(timing: marks, grams: _grams),
        if (method != null)
          ListenableBuilder(
            listenable: _grams,
            builder: (context, _) => BrewValuesFields(
              method: method,
              controller: _values,
              extraFields: _stored?.values.present ?? const {},
              helperOf: _helperOf,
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
