import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/stock/depletion_prompt.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';
import 'widgets/lot_fields.dart';

/// Adds a bag to [coffeeId], or edits bag [lotId].
class LotFormScreen extends ConsumerWidget {
  const LotFormScreen({this.coffeeId, this.lotId, super.key})
    : assert((coffeeId == null) != (lotId == null), 'pass exactly one id');

  final String? coffeeId;
  final String? lotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = lotId;
    if (id == null) return _LotForm(coffeeId: coffeeId!);
    final all = ref.watch(lotStocksProvider).value;
    final stock = all?.where((s) => s.lot.id == id).firstOrNull;
    return stock == null
        ? Scaffold(appBar: AppBar())
        : _LotForm(coffeeId: stock.lot.coffeeId, stock: stock);
  }
}

class _LotForm extends ConsumerStatefulWidget {
  const _LotForm({required this.coffeeId, this.stock});

  final String coffeeId;

  /// The bag being edited, or null to add one.
  final LotStock? stock;

  @override
  ConsumerState<_LotForm> createState() => _LotFormState();
}

class _LotFormState extends ConsumerState<_LotForm> {
  final _formKey = GlobalKey<FormState>();
  late final _fields = LotFieldsController(lot: widget.stock?.lot);
  bool _saving = false;

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _fields.toDraft();
    if (_saving || !_formKey.currentState!.validate() || draft == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(lotsRepositoryProvider);
    final depletion = ref.read(depletionServiceProvider);
    final lotId = widget.stock?.lot.id;
    setState(() => _saving = true);
    try {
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
    } on Exception {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.commonSaveError)));
    }
  }

  /// Warns, without blocking, when the weight is below what brews used.
  String? _weightHelper(AppLocalizations l10n) {
    final used = widget.stock?.usedGrams ?? 0;
    final grams = _fields.weightGrams;
    return grams != null && grams < used
        ? l10n.lotWeightBelowUsed(used.round())
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.stock == null ? l10n.lotNew : l10n.lotEditTitle),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(Spacing.m),
          children: [
            ListenableBuilder(
              listenable: _fields.weight,
              builder: (context, _) => LotFields(
                controller: _fields,
                weightRequired: true,
                weightHelperText: _weightHelper(l10n),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: HandedActionArea(
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(l10n.commonSave),
        ),
      ),
    );
  }
}
