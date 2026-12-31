import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/photos/photo_providers.dart';
import '../../../core/photos/photo_store.dart';
import '../../../core/stock/depletion_prompt.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/waiting_page.dart';
import '../../scan/data/scan_models.dart';
import '../data/coffees_providers.dart';
import 'widgets/bag_history_section.dart';
import 'widgets/lot_fields.dart';

/// Adds a bag to [coffeeId], or edits bag [lotId].
class LotFormScreen extends ConsumerWidget {
  const LotFormScreen({this.coffeeId, this.lotId, this.fromScan, super.key})
    : assert((coffeeId == null) != (lotId == null), 'pass exactly one id');

  final String? coffeeId;
  final String? lotId;

  /// A label read as this coffee: prefills the new bag and may carry the
  /// coffee's photo (saved with the bag, else deleted).
  final ScanAddBag? fromScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = lotId;
    if (id == null) return _LotForm(coffeeId: coffeeId!, fromScan: fromScan);
    final state = ref.watch(lotStocksProvider);
    final stock = state.value?.where((s) => s.lot.id == id).firstOrNull;
    return stock == null
        ? WaitingPage(of: [state])
        : _LotForm(coffeeId: stock.lot.coffeeId, stock: stock);
  }
}

class _LotForm extends ConsumerStatefulWidget {
  const _LotForm({required this.coffeeId, this.stock, this.fromScan});

  final String coffeeId;

  /// The label read for a new bag.
  final ScanAddBag? fromScan;

  /// The bag being edited, or null to add one.
  final LotStock? stock;

  @override
  ConsumerState<_LotForm> createState() => _LotFormState();
}

class _LotFormState extends ConsumerState<_LotForm> {
  final _page = FormPageController();
  late final LotFieldsController _fields;
  bool _ready = false;
  bool _saved = false;
  PhotoStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Needs the locale for the price text, so it cannot be built in initState.
    if (_ready) return;
    _ready = true;
    _fields = LotFieldsController(
      lot: widget.stock?.lot,
      locale: Localizations.localeOf(context).toString(),
    );
    final scan = widget.fromScan;
    if (scan != null) {
      _store = ref.read(photoStoreProvider);
      _fields.prefill(
        weightGrams: scan.bag.weightGrams,
        roastDate: scan.bag.roastDate,
        price: scan.bag.price,
      );
      _page.markDirty();
    }
    _fields.addListener(_page.markDirty);
  }

  @override
  void dispose() {
    if (_ready) _fields.dispose();
    final photo = widget.fromScan?.photoPath;
    final store = _store;
    if (!_saved && photo != null && store != null) {
      unawaited(store.delete(photo));
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _fields.toDraft();
    if (draft == null) return;
    final repo = ref.read(lotsRepositoryProvider);
    final depletion = ref.read(depletionServiceProvider);
    final lotId = widget.stock?.lot.id;
    final scan = widget.fromScan;
    if (scan != null) {
      final router = GoRouter.of(context);
      await ref
          .read(coffeesRepositoryProvider)
          .addBag(widget.coffeeId, draft, photoPath: scan.photoPath);
      _saved = true;
      // Like a new coffee: land on the coffee with its new bag.
      unawaited(router.pushReplacement(AppRoutes.coffee(widget.coffeeId)));
      return;
    }
    if (lotId == null) {
      await repo.insert(widget.coffeeId, draft);
    } else {
      final result = await depletion.track({
        lotId,
      }, () => repo.update(lotId, draft));
      if (!mounted) return;
      await resolveDepletion(context, ref, result);
    }
    if (mounted) context.pop();
  }

  /// Warns, without blocking, when the weight is below what brews and
  /// removals took.
  String? _weightHelper(AppLocalizations l10n) {
    final used = widget.stock?.takenGrams ?? 0;
    final grams = _fields.weightGrams;
    return grams != null && grams < used
        ? l10n.lotWeightBelowUsed(used.round())
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: widget.stock == null ? l10n.lotNew : l10n.lotEditTitle,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      children: [
        ListenableBuilder(
          listenable: _fields.weight,
          builder: (context, _) => LotFields(
            controller: _fields,
            weightRequired: true,
            weightHelperText: _weightHelper(l10n),
            firstBrewedAt: widget.stock?.firstBrewedAt,
          ),
        ),
        if (widget.stock case final stock?)
          BagHistorySection(lotId: stock.lot.id),
      ],
    );
  }
}
